import '../../../domain/models/pending_sms_transaction.dart';
import '../../../domain/models/sms_account_mapping.dart';
import '../../../domain/models/transaction_record.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'sms_account_matcher.dart';

/// Classification returned by [SmsDuplicateDetector.evaluate].
enum SmsDuplicateDisposition {
  /// Incoming transaction is distinct from existing pending and ledger records.
  notDuplicate,

  /// High-confidence duplicate supported by strong multi-factor evidence
  /// (for example, matching transaction reference ID on the same account,
  /// unchanged resulting balance on the same transaction, or identical
  /// bank-provided SMS timestamp + transaction details).
  likelyDuplicate,

  /// Uncertain overlap where key disambiguating fields are absent (for example,
  /// matching a manual ledger entry without a balance/reference ID, or missing
  /// reliable account identification). Routed to Pending SMS Review rather than
  /// silently discarded or auto-recorded.
  uncertainReviewRequired,
}

/// Immutable evaluation result returned by [SmsDuplicateDetector].
class SmsDuplicateEvaluation {
  /// Creates an [SmsDuplicateEvaluation].
  const SmsDuplicateEvaluation({
    required this.disposition,
    this.matchedRecordId,
    this.reason,
    this.matchedFactors = const <String>[],
  });

  /// Non-duplicate outcome.
  const SmsDuplicateEvaluation.notDuplicate()
    : this(disposition: SmsDuplicateDisposition.notDuplicate);

  /// Duplicate classification.
  final SmsDuplicateDisposition disposition;

  /// ID of the existing pending or ledger transaction that matched, if any.
  final String? matchedRecordId;

  /// Human-readable explanation shown in Pending SMS Review warnings.
  final String? reason;

  /// Diagnostic list of factors that contributed to the decision.
  final List<String> matchedFactors;

  /// Whether this incoming SMS should be flagged as a possible duplicate
  /// (blocking Auto-Sync and Quick Accept and routing to Pending SMS Review).
  bool get isDuplicateOrUncertain =>
      disposition != SmsDuplicateDisposition.notDuplicate;
}

/// Normalized transaction snapshot compared by [SmsDuplicateDetector].
///
/// All optional fields remain `null` when unavailable from a bank's SMS format;
/// missing values are never invented.
class SmsDuplicateCandidate {
  /// Creates an [SmsDuplicateCandidate].
  const SmsDuplicateCandidate({
    required this.id,
    required this.exactFingerprint,
    required this.bankName,
    this.bankFormat,
    this.matchedAccountId,
    this.accountReference,
    required this.transactionType,
    required this.amountMinor,
    required this.currency,
    this.availableBalanceMinor,
    this.transactionReference,
    required this.description,
    required this.occurredAt,
    required this.hasExplicitSmsTimestamp,
    this.isManualEntry = false,
  });

  /// Builds a candidate from a newly parsed incoming SMS transaction.
  factory SmsDuplicateCandidate.fromParsed({
    required String id,
    required String exactFingerprint,
    required ParsedSmsTransaction parsed,
    required SmsBankFormat bankFormat,
    required int amountMinor,
    required String currency,
    required DateTime occurredAt,
    String? matchedAccountId,
  }) {
    final String? extractedRef =
        SmsDuplicateDetector.normalizeTransactionReference(
          parsed.transactionReference,
        ) ??
        SmsDuplicateDetector.extractTransactionReference(
          rawSms: parsed.rawSms,
          description: parsed.description,
          bankFormat: bankFormat,
        );
    return SmsDuplicateCandidate(
      id: id,
      exactFingerprint: exactFingerprint,
      bankName: parsed.bankName,
      bankFormat: bankFormat.isKnown ? bankFormat : null,
      matchedAccountId: matchedAccountId,
      accountReference: parsed.accountReference,
      transactionType: parsed.transactionType.name,
      amountMinor: amountMinor,
      currency: currency.trim().toUpperCase(),
      availableBalanceMinor: parsed.resolvedAvailableBalanceMinor,
      transactionReference: extractedRef,
      description: parsed.description,
      occurredAt: occurredAt,
      hasExplicitSmsTimestamp: SmsDuplicateDetector.hasEmbeddedSmsTimestamp(
        bankFormat: bankFormat,
        hasOccurredAt: parsed.occurredAt != null,
      ),
      isManualEntry: false,
    );
  }

  /// Builds a candidate from a persisted [PendingSmsTransaction].
  factory SmsDuplicateCandidate.fromPending(PendingSmsTransaction pending) {
    final SmsBankFormat? format = SmsAccountMatcher.tryParseBankFormat(
      pending.bankFormat,
    );
    final String? extractedRef =
        SmsDuplicateDetector.extractTransactionReference(
          rawSms: pending.rawSms,
          description: pending.description,
          bankFormat: format,
        );
    return SmsDuplicateCandidate(
      id: pending.id,
      exactFingerprint: pending.exactFingerprint,
      bankName: pending.bankName,
      bankFormat: format,
      matchedAccountId: pending.matchedAccountId,
      accountReference: pending.accountReference,
      transactionType: pending.transactionType,
      amountMinor: pending.amountMinor,
      currency: pending.currency.trim().toUpperCase(),
      availableBalanceMinor: pending.availableBalanceMinor,
      transactionReference: extractedRef,
      description: pending.description,
      occurredAt: pending.occurredAt,
      hasExplicitSmsTimestamp: SmsDuplicateDetector.hasEmbeddedSmsTimestamp(
        bankFormat: format,
        hasOccurredAt: true,
      ),
      isManualEntry: false,
    );
  }

  /// Builds a candidate from a persisted ledger [TransactionRecord].
  factory SmsDuplicateCandidate.fromLedgerRecord(TransactionRecord record) {
    final SmsBankFormat? format = SmsDuplicateDetector.tryInferBankFormatByName(
      record.bankName,
    );
    final String? extractedRef =
        SmsDuplicateDetector.extractTransactionReference(
          rawSms: null,
          description: record.description,
          bankFormat: format,
        );
    return SmsDuplicateCandidate(
      id: record.id,
      exactFingerprint: record.smsDedupKey ?? record.id,
      bankName: record.bankName,
      bankFormat: format,
      matchedAccountId: record.accountId,
      accountReference: record.accountReference,
      transactionType: record.transactionType.dbValue,
      amountMinor: record.amountMinor,
      currency: record.currency.trim().toUpperCase(),
      availableBalanceMinor: record.availableBalanceMinor,
      transactionReference: extractedRef,
      description: record.description,
      occurredAt: record.occurredAt,
      hasExplicitSmsTimestamp:
          record.source != TransactionSource.manual &&
          SmsDuplicateDetector.hasEmbeddedSmsTimestamp(
            bankFormat: format,
            hasOccurredAt: true,
          ),
      isManualEntry: record.source == TransactionSource.manual,
    );
  }

  final String id;
  final String exactFingerprint;
  final String bankName;
  final SmsBankFormat? bankFormat;
  final String? matchedAccountId;
  final String? accountReference;
  final String transactionType;
  final int amountMinor;
  final String currency;
  final int? availableBalanceMinor;
  final String? transactionReference;
  final String description;
  final DateTime occurredAt;
  final bool hasExplicitSmsTimestamp;
  final bool isManualEntry;
}

/// Comprehensive, transaction-aware SMS duplicate detector supporting all seven
/// Sri Lankan banks with flexible adaptation to each bank's available fields.
///
/// Evaluates up to seven criteria without requiring all seven to be present and
/// without using a fixed five-minute window as the primary duplicate rule:
/// 1. Bank identity
/// 2. Account identity (mapped account ID and/or account reference)
/// 3. Transaction direction (credit/debit)
/// 4. Exact transaction amount and currency
/// 5. Resulting account balance (validating credit/debit progression vs
///    unchanged balance)
/// 6. Bank-provided transaction reference ID (when available)
/// 7. Transaction date and time (using actual SMS timestamp precision)
class SmsDuplicateDetector {
  /// Creates an [SmsDuplicateDetector].
  const SmsDuplicateDetector();

  static final RegExp _explicitReferencePattern = RegExp(
    r'\b(?:Ref(?:erence)?(?:\s*(?:No\.?|ID|#))?|(?:Txn|Transaction)\s*(?:ID|Ref|No\.?)|Trace(?:\s*No\.?)?|RRN)\s*[:#-]?\s*([A-Za-z0-9][A-Za-z0-9-]{3,31})\b',
    caseSensitive: false,
  );
  static final RegExp _dateLikeTokenPattern = RegExp(
    r'^(?:\d{2,4}-\d{2}-\d{2,4}|\d{2}-\d{2})$',
  );
  static final RegExp _trailingDigitsPattern = RegExp(r'(\d{4,})$');
  static final RegExp _shortTrailingDigitsPattern = RegExp(r'(\d{3,})$');

  static const Set<String> _ignoredReferenceTokens = <String>{
    'NO',
    'ID',
    'IS',
    'THE',
    'FOR',
    'SMS',
    'BAL',
    'LKR',
    'USD',
    'RS',
    'TO',
    'FROM',
    'AT',
    'ON',
    'BY',
    'OF',
    'SUCCESSFUL',
  };

  /// Whether [bankFormat] embeds an explicit transaction timestamp inside the
  /// SMS body (Bank of Ceylon SMS alerts do not include a transaction time and
  /// fall back to notification arrival time).
  static bool hasEmbeddedSmsTimestamp({
    required SmsBankFormat? bankFormat,
    required bool hasOccurredAt,
  }) {
    if (!hasOccurredAt) {
      return false;
    }
    if (bankFormat == SmsBankFormat.bankOfCeylon) {
      return false;
    }
    return true;
  }

  /// Whether [bankFormat] includes second-level precision in its SMS body
  /// timestamp (`Sampath`, `PABC`, `Seylan`).
  static bool hasSecondPrecisionSmsTimestamp(SmsBankFormat? bankFormat) {
    return bankFormat == SmsBankFormat.sampathBank ||
        bankFormat == SmsBankFormat.panAsiaBank ||
        bankFormat == SmsBankFormat.seylanBank;
  }

  /// Attempts to infer an [SmsBankFormat] from a persisted [bankName].
  static SmsBankFormat? tryInferBankFormatByName(String bankName) {
    final String normalized = bankName.trim().toLowerCase();
    if (normalized.isEmpty) {
      return null;
    }
    for (final SmsBankFormat format in SmsBankFormat.values) {
      if (format.isKnown && format.bankName.toLowerCase() == normalized) {
        return format;
      }
    }
    if (normalized.contains('bank of ceylon') ||
        RegExp(r'\bboc\b').hasMatch(normalized)) {
      return SmsBankFormat.bankOfCeylon;
    }
    if (normalized.contains('commercial bank') ||
        RegExp(r'\bcomb(?:ank)?\b').hasMatch(normalized)) {
      return SmsBankFormat.commercialBankOfCeylon;
    }
    if (normalized.contains('hatton national') ||
        RegExp(r'\bhnb\b').hasMatch(normalized)) {
      return SmsBankFormat.hattonNationalBank;
    }
    if (normalized.contains("people's bank") ||
        normalized.contains('peoples bank') ||
        RegExp(r'\bpb\b').hasMatch(normalized)) {
      return SmsBankFormat.peoplesBank;
    }
    if (normalized.contains('sampath') ||
        RegExp(r'\bsamp\b').hasMatch(normalized)) {
      return SmsBankFormat.sampathBank;
    }
    if (normalized.contains('pan asia') ||
        RegExp(r'\bpabc\b').hasMatch(normalized)) {
      return SmsBankFormat.panAsiaBank;
    }
    if (normalized.contains('seylan')) {
      return SmsBankFormat.seylanBank;
    }
    return null;
  }

  /// Normalizes a bank-provided transaction reference ID, or returns `null` if
  /// blank or invalid. Never invents a reference ID.
  static String? normalizeTransactionReference(String? raw) {
    if (raw == null) {
      return null;
    }
    final String cleaned = raw.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9-]'),
      '',
    );
    if (cleaned.length < 4 || _ignoredReferenceTokens.contains(cleaned)) {
      return null;
    }
    if (!RegExp(r'[0-9]').hasMatch(cleaned) ||
        _dateLikeTokenPattern.hasMatch(cleaned)) {
      return null;
    }
    return cleaned;
  }

  /// Extracts a genuine bank-provided transaction reference ID from [rawSms]
  /// or [description] when explicitly labeled; returns `null` if none exists.
  ///
  /// Never invents reference IDs and never extracts counterparty/beneficiary
  /// account numbers (such as PABC CEFT slash-delimited account fields) as
  /// transaction references.
  static String? extractTransactionReference({
    String? rawSms,
    String? description,
    SmsBankFormat? bankFormat,
  }) {
    final List<String> sources = <String>[
      if (rawSms != null && rawSms.trim().isNotEmpty) rawSms,
      if (description != null && description.trim().isNotEmpty) description,
    ];
    for (final String text in sources) {
      final RegExpMatch? explicit = _explicitReferencePattern.firstMatch(text);
      if (explicit != null) {
        final String? normalized = normalizeTransactionReference(
          explicit.group(1),
        );
        if (normalized != null) {
          return normalized;
        }
      }
    }
    return null;
  }

  /// Evaluates [incoming] against non-dismissed [existingPending] and
  /// committed [existingLedger] records.
  SmsDuplicateEvaluation evaluate({
    required SmsDuplicateCandidate incoming,
    required List<SmsDuplicateCandidate> existingPending,
    required List<SmsDuplicateCandidate> existingLedger,
  }) {
    final List<SmsDuplicateCandidate> pool = <SmsDuplicateCandidate>[
      ...existingLedger,
      ...existingPending,
    ];

    SmsDuplicateEvaluation? bestUncertain;

    for (final SmsDuplicateCandidate existing in pool) {
      if (existing.exactFingerprint == incoming.exactFingerprint ||
          existing.id == incoming.id) {
        continue;
      }

      final SmsDuplicateEvaluation comparison = _comparePair(
        incoming: incoming,
        existing: existing,
      );
      if (comparison.disposition == SmsDuplicateDisposition.likelyDuplicate) {
        return comparison;
      }
      if (comparison.disposition ==
              SmsDuplicateDisposition.uncertainReviewRequired &&
          bestUncertain == null) {
        bestUncertain = comparison;
      }
    }

    return bestUncertain ?? const SmsDuplicateEvaluation.notDuplicate();
  }

  SmsDuplicateEvaluation _comparePair({
    required SmsDuplicateCandidate incoming,
    required SmsDuplicateCandidate existing,
  }) {
    // 1. Bank identity check.
    if (!_banksCompatible(incoming, existing)) {
      return const SmsDuplicateEvaluation.notDuplicate();
    }

    // 2. Account identity check.
    final _AccountComparison accountComparison = _compareAccounts(
      incoming,
      existing,
    );
    if (accountComparison == _AccountComparison.different) {
      return const SmsDuplicateEvaluation.notDuplicate();
    }

    // 3. Transaction reference ID check (highest-signal discriminator when present).
    final String? incomingRef = incoming.transactionReference;
    final String? existingRef = existing.transactionReference;
    if (incomingRef != null && existingRef != null) {
      if (incomingRef != existingRef) {
        // Different bank-provided transaction references prove two distinct
        // genuine transactions even if amount, account, and time match.
        return const SmsDuplicateEvaluation.notDuplicate();
      }
      // Same transaction reference ID on the same bank & non-conflicting account.
      // Guard against bank reference ID reuse (e.g., daily/monthly sequence
      // resets) by checking balance contradiction and multi-day separation.
      final bool sameDirectionAndAmount =
          incoming.transactionType == existing.transactionType &&
          incoming.amountMinor == existing.amountMinor &&
          incoming.currency == existing.currency;
      final bool balanceContradictsDuplicate =
          incoming.availableBalanceMinor != null &&
          existing.availableBalanceMinor != null &&
          incoming.availableBalanceMinor != existing.availableBalanceMinor;
      final bool farApartExplicitDates =
          incoming.hasExplicitSmsTimestamp &&
          existing.hasExplicitSmsTimestamp &&
          incoming.occurredAt.difference(existing.occurredAt).abs() >
              const Duration(hours: 24);

      if (!sameDirectionAndAmount &&
          (farApartExplicitDates || balanceContradictsDuplicate)) {
        // Reused bank reference ID on a clearly different transaction.
        return const SmsDuplicateEvaluation.notDuplicate();
      }
      if (accountComparison == _AccountComparison.matched &&
          sameDirectionAndAmount &&
          !balanceContradictsDuplicate &&
          !farApartExplicitDates) {
        return SmsDuplicateEvaluation(
          disposition: SmsDuplicateDisposition.likelyDuplicate,
          matchedRecordId: existing.id,
          reason:
              'Duplicate transaction reference ($incomingRef) already recorded '
              'for this account.',
          matchedFactors: const <String>[
            'bank',
            'account',
            'transactionReference',
            'direction',
            'amount',
          ],
        );
      }
      return SmsDuplicateEvaluation(
        disposition: SmsDuplicateDisposition.uncertainReviewRequired,
        matchedRecordId: existing.id,
        reason:
            'Matches transaction reference ($incomingRef) on an existing '
            'record; review before confirming.',
        matchedFactors: const <String>['bank', 'transactionReference'],
      );
    }

    // 4. Direction, exact amount, and currency checks.
    if (incoming.transactionType != existing.transactionType ||
        incoming.amountMinor != existing.amountMinor ||
        incoming.currency != existing.currency) {
      return const SmsDuplicateEvaluation.notDuplicate();
    }

    // 5. Resulting account balance progression check (when both balances exist).
    final int? incomingBal = incoming.availableBalanceMinor;
    final int? existingBal = existing.availableBalanceMinor;
    if (incomingBal != null && existingBal != null) {
      final int delta = incomingBal - existingBal;
      final bool isCredit = incoming.transactionType == 'credit';
      final bool isDebit = incoming.transactionType == 'debit';

      // Credit increased balance by amount (or reverse order), or debit
      // decreased balance by amount (or reverse order) -> genuine distinct txns.
      if ((isCredit &&
              (delta == incoming.amountMinor ||
                  delta == -incoming.amountMinor)) ||
          (isDebit &&
              (delta == -incoming.amountMinor ||
                  delta == incoming.amountMinor))) {
        return const SmsDuplicateEvaluation.notDuplicate();
      }

      // Different resulting balances without a matching reference ID indicate
      // separate transactions (for example, with an intervening fee or txn).
      if (incomingBal != existingBal) {
        return const SmsDuplicateEvaluation.notDuplicate();
      }

      // Unchanged resulting balance with matching bank, direction, amount, and
      // currency.
      final bool descriptionsCompatible = _descriptionsCompatible(
        incoming.description,
        existing.description,
      );
      if (accountComparison == _AccountComparison.matched &&
          descriptionsCompatible) {
        // When both carry an explicit bank-provided SMS timestamp that differs,
        // treat as uncertain review rather than silently discarding.
        if (incoming.hasExplicitSmsTimestamp &&
            existing.hasExplicitSmsTimestamp &&
            !_smsTimestampsMatch(incoming, existing)) {
          return SmsDuplicateEvaluation(
            disposition: SmsDuplicateDisposition.uncertainReviewRequired,
            matchedRecordId: existing.id,
            reason:
                'Same amount and unchanged balance as an earlier transaction '
                'with a different timestamp; review before confirming.',
            matchedFactors: const <String>[
              'bank',
              'account',
              'direction',
              'amount',
              'unchangedBalance',
            ],
          );
        }
        return SmsDuplicateEvaluation(
          disposition: SmsDuplicateDisposition.likelyDuplicate,
          matchedRecordId: existing.id,
          reason:
              'Same transaction amount and unchanged resulting balance as an '
              'existing record.',
          matchedFactors: const <String>[
            'bank',
            'account',
            'direction',
            'amount',
            'unchangedBalance',
            'description',
          ],
        );
      }

      // Account could not be confirmed reliably or descriptions differ with
      // unchanged balance -> route to Pending SMS Review as uncertain.
      return SmsDuplicateEvaluation(
        disposition: SmsDuplicateDisposition.uncertainReviewRequired,
        matchedRecordId: existing.id,
        reason:
            'Same amount and unchanged resulting balance as an existing '
            'transaction; review carefully before confirming.',
        matchedFactors: const <String>[
          'bank',
          'direction',
          'amount',
          'unchangedBalance',
        ],
      );
    }

    // 6. Manual ledger entry overlap (manual entries lack SMS balances and
    //    reference IDs and have user-entered descriptions).
    if (existing.isManualEntry) {
      final Duration diff = incoming.occurredAt
          .difference(existing.occurredAt)
          .abs();
      if (accountComparison == _AccountComparison.matched &&
          diff <= const Duration(minutes: 10)) {
        return SmsDuplicateEvaluation(
          disposition: SmsDuplicateDisposition.uncertainReviewRequired,
          matchedRecordId: existing.id,
          reason:
              'Matches a manual transaction for the same account and amount; '
              'review before confirming.',
          matchedFactors: const <String>[
            'account',
            'direction',
            'amount',
            'manualOverlap',
          ],
        );
      }
      return const SmsDuplicateEvaluation.notDuplicate();
    }

    // 7. SMS-provided timestamp + description check (primary discriminator for
    //    banks that omit balance & reference ID, such as Commercial Bank,
    //    Sampath Bank, and Seylan Bank, or when balance is missing).
    final bool descriptionsMatch = _descriptionsCompatible(
      incoming.description,
      existing.description,
    );
    if (incoming.hasExplicitSmsTimestamp && existing.hasExplicitSmsTimestamp) {
      if (!_smsTimestampsMatch(incoming, existing)) {
        // Different bank-provided transaction timestamps with no matching
        // reference ID and no unchanged balance -> genuine distinct txns.
        return const SmsDuplicateEvaluation.notDuplicate();
      }
      if (!descriptionsMatch) {
        // Same minute (for minute-precision banks) but different merchant/payee.
        return const SmsDuplicateEvaluation.notDuplicate();
      }
      if (accountComparison == _AccountComparison.matched) {
        return SmsDuplicateEvaluation(
          disposition: SmsDuplicateDisposition.likelyDuplicate,
          matchedRecordId: existing.id,
          reason:
              'Matches an existing transaction with the same account, amount, '
              'description, and transaction time.',
          matchedFactors: const <String>[
            'bank',
            'account',
            'direction',
            'amount',
            'description',
            'transactionTimestamp',
          ],
        );
      }
      return SmsDuplicateEvaluation(
        disposition: SmsDuplicateDisposition.uncertainReviewRequired,
        matchedRecordId: existing.id,
        reason:
            'Matches an existing transaction with the same amount, description, '
            'and transaction time, but account identity is unconfirmed.',
        matchedFactors: const <String>[
          'bank',
          'direction',
          'amount',
          'description',
          'transactionTimestamp',
        ],
      );
    }

    // 8. Missing reference ID, missing balance, and no embedded SMS timestamp
    //    (e.g., BOC SMS with truncated/missing balance): never reject
    //    automatically; only flag as uncertain for Pending SMS Review when
    //    account, description, and arrival time closely overlap.
    final Duration arrivalDiff = incoming.occurredAt
        .difference(existing.occurredAt)
        .abs();
    if (descriptionsMatch &&
        accountComparison == _AccountComparison.matched &&
        arrivalDiff <= const Duration(minutes: 2)) {
      return SmsDuplicateEvaluation(
        disposition: SmsDuplicateDisposition.uncertainReviewRequired,
        matchedRecordId: existing.id,
        reason:
            'Missing balance and reference ID; overlaps with an existing '
            'transaction on the same account. Review before confirming.',
        matchedFactors: const <String>[
          'bank',
          'account',
          'direction',
          'amount',
          'description',
        ],
      );
    }

    return const SmsDuplicateEvaluation.notDuplicate();
  }

  static bool _banksCompatible(
    SmsDuplicateCandidate a,
    SmsDuplicateCandidate b,
  ) {
    if (a.bankFormat != null && b.bankFormat != null) {
      return a.bankFormat == b.bankFormat;
    }
    if (a.isManualEntry || b.isManualEntry) {
      // Manual entries may have custom account names as bankName; account ID
      // matching handles isolation in _compareAccounts.
      return true;
    }
    return a.bankName.trim().toLowerCase() == b.bankName.trim().toLowerCase();
  }

  static _AccountComparison _compareAccounts(
    SmsDuplicateCandidate a,
    SmsDuplicateCandidate b,
  ) {
    final String idA = a.matchedAccountId?.trim() ?? '';
    final String idB = b.matchedAccountId?.trim() ?? '';
    if (idA.isNotEmpty && idB.isNotEmpty) {
      if (idA != idB) {
        return _AccountComparison.different;
      }
      // Even if both mapped to the same Dhare account (e.g., bank-wide default),
      // distinct bank account references prove different underlying accounts.
      final _AccountComparison refCheck = _compareAccountReferences(
        a.accountReference,
        b.accountReference,
      );
      if (refCheck == _AccountComparison.different) {
        return _AccountComparison.different;
      }
      return _AccountComparison.matched;
    }

    final _AccountComparison refComparison = _compareAccountReferences(
      a.accountReference,
      b.accountReference,
    );
    if (refComparison != _AccountComparison.unknown) {
      return refComparison;
    }

    return _AccountComparison.unknown;
  }

  static _AccountComparison _compareAccountReferences(
    String? rawA,
    String? rawB,
  ) {
    final String normA = SmsAccountMapping.normalizeAccountReference(rawA);
    final String normB = SmsAccountMapping.normalizeAccountReference(rawB);
    // Purely masked wildcard placeholders (e.g., Commercial Bank '#**' -> '**')
    // contain no identifying digits and cannot prove same or different accounts.
    if (normA.isEmpty ||
        normB.isEmpty ||
        !RegExp(r'\d').hasMatch(normA) ||
        !RegExp(r'\d').hasMatch(normB)) {
      return _AccountComparison.unknown;
    }
    if (normA == normB) {
      return _AccountComparison.matched;
    }
    // Compare trailing visible digits when one reference is masked differently
    // (for example, 'XXXXXXXXXX906' vs '****906').
    final String? digitsA =
        _trailingDigitsPattern.firstMatch(normA)?.group(1) ??
        _shortTrailingDigitsPattern.firstMatch(normA)?.group(1);
    final String? digitsB =
        _trailingDigitsPattern.firstMatch(normB)?.group(1) ??
        _shortTrailingDigitsPattern.firstMatch(normB)?.group(1);
    if (digitsA != null && digitsB != null) {
      if (digitsA == digitsB ||
          digitsA.endsWith(digitsB) ||
          digitsB.endsWith(digitsA)) {
        return _AccountComparison.matched;
      }
      return _AccountComparison.different;
    }
    return _AccountComparison.different;
  }

  static bool _smsTimestampsMatch(
    SmsDuplicateCandidate a,
    SmsDuplicateCandidate b,
  ) {
    final SmsBankFormat? format = a.bankFormat ?? b.bankFormat;
    if (hasSecondPrecisionSmsTimestamp(format)) {
      return a.occurredAt.difference(b.occurredAt).abs() <=
          const Duration(seconds: 1);
    }
    return a.occurredAt.year == b.occurredAt.year &&
        a.occurredAt.month == b.occurredAt.month &&
        a.occurredAt.day == b.occurredAt.day &&
        a.occurredAt.hour == b.occurredAt.hour &&
        a.occurredAt.minute == b.occurredAt.minute;
  }

  static bool _descriptionsCompatible(String rawA, String rawB) {
    final String normA = _normalizeDescription(rawA);
    final String normB = _normalizeDescription(rawB);
    if (normA.isEmpty || normB.isEmpty) {
      return true;
    }
    return normA == normB;
  }

  static String _normalizeDescription(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
  }
}

enum _AccountComparison { matched, different, unknown }
