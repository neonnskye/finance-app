import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/mock_sms_samples.dart';
import '../../domain/models/incoming_sms_notification.dart';
import '../../domain/models/parsed_sms_transaction.dart';
import '../../domain/services/sms_notification_source.dart';
import '../../domain/services/sms_transaction_parser.dart';
import '../../domain/services/sms_transaction_validator.dart';

/// Result of attempting to save a reviewed transaction to temporary demo
/// storage.
enum SmsAddTransactionStatus {
  added,
  duplicate,
  invalid;

  /// Whether the transaction was added to temporary storage.
  bool get isAdded => this == SmsAddTransactionStatus.added;
}

/// Per-currency aggregate totals for confirmed transactions in demo memory.
class SmsCurrencySummary {
  /// Creates an immutable [SmsCurrencySummary].
  const SmsCurrencySummary({
    required this.currency,
    required this.transactionCount,
    required this.totalDebit,
    required this.totalCredit,
  });

  /// Currency code (for example, `'LKR'` or `'USD'`).
  final String currency;

  /// Number of confirmed transactions in [currency].
  final int transactionCount;

  /// Sum of debit amounts in [currency].
  final double totalDebit;

  /// Sum of credit amounts in [currency].
  final double totalCredit;
}

/// A live transaction detected from an incoming SMS notification that is
/// awaiting explicit user Review or Dismiss before saving.
class PendingDetectedTransaction {
  /// Creates an immutable [PendingDetectedTransaction].
  const PendingDetectedTransaction({
    required this.notification,
    required this.transaction,
    required this.validationResult,
  });

  /// Source SMS notification payload.
  final IncomingSmsNotification notification;

  /// Parsed debit or credit transaction candidate.
  final ParsedSmsTransaction transaction;

  /// Validation outcome for [transaction].
  final SmsValidationResult validationResult;
}

/// State holder for the standalone [SmsParserDemoScreen].
class SmsParserDemoViewModel extends ChangeNotifier {
  /// Creates an [SmsParserDemoViewModel].
  SmsParserDemoViewModel({
    List<MockSmsSample> samples = MockSmsSamples.all,
    this.parser = const SmsTransactionParser.development(),
    this.validator = const SmsTransactionValidator(),
    this._notificationSource = const MethodChannelSmsNotificationSource(),
  }) : assert(samples.isNotEmpty, 'samples must not be empty'),
       samples = List.unmodifiable(samples),
       _selectedSample = samples.first {
    _incomingSubscription = _notificationSource.incomingNotifications.listen(
      _handleIncomingNotification,
      onError: (Object error) {},
    );
    _actionSubscription = _notificationSource.confirmationNotificationActions
        .listen(_handleConfirmationAction, onError: (Object error) {});
  }

  /// Predefined fictional SMS samples available for testing in the demo.
  final List<MockSmsSample> samples;

  /// Parser service used to extract transaction details from SMS messages.
  final SmsTransactionParser parser;

  /// Validator service used to check extracted transactions.
  final SmsTransactionValidator validator;

  final SmsNotificationSource _notificationSource;

  MockSmsSample _selectedSample;
  SmsParseResult? _parseResult;
  SmsValidationResult? _validationResult;
  ParsedSmsTransaction? _lastConfirmedTransaction;
  final List<ParsedSmsTransaction> _confirmedTransactions = [];
  final List<PendingDetectedTransaction> _pendingTransactions = [];
  final Set<String> _seenNotificationFingerprints = <String>{};
  final Set<String> _liveTransactionIds = <String>{};

  PendingDetectedTransaction? _pendingReviewRequest;
  IncomingSmsNotification? _lastIgnoredNotification;
  int _ignoredNotificationCount = 0;

  bool _isNotificationAccessEnabled = false;
  bool _areAppNotificationsEnabled = false;
  bool _isCheckingNotificationStatus = false;

  int _parseSequence = 0;
  int _liveSequence = 0;
  bool _isDisposed = false;

  StreamSubscription<IncomingSmsNotification>? _incomingSubscription;
  StreamSubscription<SmsConfirmationNotificationAction>? _actionSubscription;

  /// Currently selected mock SMS sample.
  MockSmsSample get selectedSample => _selectedSample;

  /// Latest parse result, or `null` when no parse has been run yet/since reset.
  SmsParseResult? get parseResult => _parseResult;

  /// Latest validation result when parsing succeeded; otherwise `null`.
  SmsValidationResult? get validationResult => _validationResult;

  /// Whether the user has run parsing on the current sample.
  bool get hasAttemptedParse => _parseResult != null;

  /// Extracted transaction when parsing succeeded; otherwise `null`.
  ParsedSmsTransaction? get parsedTransaction => _parseResult?.transaction;

  /// Error message when parsing failed; otherwise `null`.
  String? get parseErrorMessage =>
      _parseResult?.isFailure == true ? _parseResult?.errorMessage : null;

  /// Whether parsing succeeded and validation allows proceeding to review.
  bool get canProceedToReview =>
      (_parseResult?.isSuccess ?? false) &&
      (_validationResult?.canProceedToReview ?? false);

  /// Most recently confirmed transaction for the active parse step, or `null`.
  ParsedSmsTransaction? get confirmedTransaction => _lastConfirmedTransaction;

  /// Whether the active parse step has a confirmed transaction.
  bool get hasConfirmedTransaction => _lastConfirmedTransaction != null;

  /// All transactions saved in temporary in-memory storage (newest first).
  List<ParsedSmsTransaction> get confirmedTransactions =>
      List.unmodifiable(_confirmedTransactions);

  /// Total number of confirmed transactions in temporary storage.
  int get confirmedCount => _confirmedTransactions.length;

  /// Whether temporary storage contains at least one confirmed transaction.
  bool get hasConfirmedTransactions => _confirmedTransactions.isNotEmpty;

  /// Whether Android Notification Listener access is currently enabled.
  bool get isNotificationAccessEnabled => _isNotificationAccessEnabled;

  /// Whether Dhare is currently allowed to post confirmation notifications.
  bool get areAppNotificationsEnabled => _areAppNotificationsEnabled;

  /// Whether notification permission status is currently being refreshed.
  bool get isCheckingNotificationStatus => _isCheckingNotificationStatus;

  /// Live detected transactions awaiting user Review or Dismiss (newest first).
  List<PendingDetectedTransaction> get pendingTransactions =>
      List.unmodifiable(_pendingTransactions);

  /// Number of live detected transactions awaiting Review or Dismiss.
  int get pendingTransactionCount => _pendingTransactions.length;

  /// Number of incoming notifications ignored as non-transactional.
  int get ignoredNotificationCount => _ignoredNotificationCount;

  /// Most recent incoming notification ignored as non-transactional, if any.
  IncomingSmsNotification? get lastIgnoredNotification =>
      _lastIgnoredNotification;

  /// Pending review request triggered by a Dhare confirmation notification.
  PendingDetectedTransaction? get pendingReviewRequest => _pendingReviewRequest;

  /// Returns whether [transactionId] originated from a live SMS notification.
  bool isLiveTransactionId(String transactionId) =>
      _liveTransactionIds.contains(transactionId.trim());

  /// Debit and credit totals grouped by currency so distinct currencies are
  /// never combined.
  List<SmsCurrencySummary> get currencySummaries {
    if (_confirmedTransactions.isEmpty) {
      return const [];
    }

    final Map<String, ({int count, double debit, double credit})> totals = {};
    for (final ParsedSmsTransaction tx in _confirmedTransactions) {
      final ({int count, double debit, double credit}) current =
          totals[tx.currency] ?? (count: 0, debit: 0.0, credit: 0.0);
      final double addedDebit = tx.transactionType == SmsTransactionType.debit
          ? tx.amount
          : 0.0;
      final double addedCredit = tx.transactionType == SmsTransactionType.credit
          ? tx.amount
          : 0.0;
      totals[tx.currency] = (
        count: current.count + 1,
        debit: current.debit + addedDebit,
        credit: current.credit + addedCredit,
      );
    }

    final List<String> currencies = totals.keys.toList()..sort();
    return currencies
        .map((String currency) {
          final ({int count, double debit, double credit}) entry =
              totals[currency]!;
          return SmsCurrencySummary(
            currency: currency,
            transactionCount: entry.count,
            totalDebit: entry.debit,
            totalCredit: entry.credit,
          );
        })
        .toList(growable: false);
  }

  /// Checks current Android Notification Access and app notification posting
  /// status.
  Future<void> refreshNotificationStatus() async {
    if (_isDisposed) {
      return;
    }
    _isCheckingNotificationStatus = true;
    _notifyIfActive();

    final bool accessEnabled = await _notificationSource
        .isNotificationAccessEnabled();
    final bool appNotificationsEnabled = await _notificationSource
        .areAppNotificationsEnabled();

    if (_isDisposed) {
      return;
    }
    _isNotificationAccessEnabled = accessEnabled;
    _areAppNotificationsEnabled = appNotificationsEnabled;
    _isCheckingNotificationStatus = false;
    _notifyIfActive();
  }

  /// Opens Android Notification Access system settings.
  Future<bool> openNotificationAccessSettings() {
    return _notificationSource.openNotificationAccessSettings();
  }

  /// Requests Android notification posting permission (API 33+) and refreshes
  /// status.
  Future<bool> requestAppNotificationsPermission() async {
    final bool granted = await _notificationSource
        .requestAppNotificationsPermission();
    await refreshNotificationStatus();
    return granted;
  }

  /// Consumes and clears the active [pendingReviewRequest], if one is queued.
  PendingDetectedTransaction? consumePendingReviewRequest() {
    final PendingDetectedTransaction? request = _pendingReviewRequest;
    if (request == null) {
      return null;
    }
    _pendingReviewRequest = null;
    return request;
  }

  /// Dismisses a pending live transaction without saving it to temporary
  /// storage and clears its Dhare system notification.
  void dismissPendingTransaction(String transactionId) {
    final String normalizedId = transactionId.trim();
    final int previousCount = _pendingTransactions.length;
    _pendingTransactions.removeWhere(
      (PendingDetectedTransaction item) =>
          item.transaction.id.trim() == normalizedId,
    );
    if (_pendingReviewRequest?.transaction.id.trim() == normalizedId) {
      _pendingReviewRequest = null;
    }
    unawaited(
      _notificationSource.dismissTransactionConfirmationNotification(
        normalizedId,
      ),
    );
    if (_pendingTransactions.length != previousCount) {
      _notifyIfActive();
    }
  }

  /// Selects a mock [sample] and clears any previous active parse/validation
  /// output while keeping temporary confirmed history intact.
  void selectSample(MockSmsSample sample) {
    if (_selectedSample.id == sample.id && !hasAttemptedParse) {
      return;
    }
    _selectedSample = sample;
    _parseResult = null;
    _validationResult = null;
    _lastConfirmedTransaction = null;
    _notifyIfActive();
  }

  /// Parses [selectedSample] and validates the extracted transaction if
  /// parsing succeeded.
  ///
  /// Assigns a deterministic per-parse session ID suffix so separate parse
  /// attempts of identical SMS messages can be confirmed independently while
  /// repeated confirmation of the same parsed/reviewed transaction is still
  /// blocked as a duplicate.
  void parseSelectedSample() {
    final SmsParseResult result = parser.parseSample(_selectedSample);
    _lastConfirmedTransaction = null;
    if (result.isSuccess && result.transaction != null) {
      _parseSequence += 1;
      final ParsedSmsTransaction sessionTransaction = result.transaction!
          .copyWith(id: '${result.transaction!.id}_$_parseSequence');
      _parseResult = SmsParseResult.success(
        detection: result.detection,
        transaction: sessionTransaction,
      );
      _validationResult = validator.validate(sessionTransaction);
    } else {
      _parseResult = result;
      _validationResult = null;
    }
    _notifyIfActive();
  }

  /// Validates and saves a reviewed [transaction] into the demo's temporary
  /// in-memory storage, preventing duplicates and rejecting invalid entries.
  SmsAddTransactionStatus confirmReviewedTransaction(
    ParsedSmsTransaction transaction, {
    bool? allowUnrecognizedBank,
  }) {
    final bool allowOpenBank =
        allowUnrecognizedBank ?? isLiveTransactionId(transaction.id);
    final SmsValidationResult validation = validator.validate(
      transaction,
      allowUnrecognizedBank: allowOpenBank,
    );
    if (!validation.isValid) {
      _validationResult = validation;
      _notifyIfActive();
      return SmsAddTransactionStatus.invalid;
    }

    if (_isDuplicate(transaction)) {
      _validationResult = validation;
      _notifyIfActive();
      return SmsAddTransactionStatus.duplicate;
    }

    final String normalizedId = transaction.id.trim();
    _pendingTransactions.removeWhere(
      (PendingDetectedTransaction item) =>
          item.transaction.id.trim() == normalizedId,
    );
    unawaited(
      _notificationSource.dismissTransactionConfirmationNotification(
        normalizedId,
      ),
    );

    _validationResult = validation;
    _lastConfirmedTransaction = transaction;
    _confirmedTransactions.insert(0, transaction);
    _notifyIfActive();
    return SmsAddTransactionStatus.added;
  }

  /// Removes a single confirmed transaction with [id] from temporary storage.
  void removeConfirmedTransaction(String id) {
    final int previousLength = _confirmedTransactions.length;
    _confirmedTransactions.removeWhere(
      (ParsedSmsTransaction tx) => tx.id == id,
    );
    if (_confirmedTransactions.length == previousLength) {
      return;
    }
    if (_lastConfirmedTransaction?.id == id) {
      _lastConfirmedTransaction = null;
    }
    _notifyIfActive();
  }

  /// Removes all confirmed transactions from temporary storage.
  void clearConfirmedTransactions() {
    if (_confirmedTransactions.isEmpty && _lastConfirmedTransaction == null) {
      return;
    }
    _confirmedTransactions.clear();
    _lastConfirmedTransaction = null;
    _notifyIfActive();
  }

  /// Clears the current active parse result and validation feedback, returning
  /// to sample selection while preserving temporary confirmed history.
  void reset() {
    if (_parseResult == null &&
        _validationResult == null &&
        _lastConfirmedTransaction == null) {
      return;
    }
    _parseResult = null;
    _validationResult = null;
    _lastConfirmedTransaction = null;
    _notifyIfActive();
  }

  void _handleIncomingNotification(IncomingSmsNotification notification) {
    if (_isDisposed) {
      return;
    }

    final String fingerprint = _notificationFingerprint(notification);
    if (!_seenNotificationFingerprints.add(fingerprint)) {
      return;
    }

    final SmsParseResult result = parser.parseIncomingNotification(
      notification,
    );
    if (result.isFailure || result.transaction == null) {
      _ignoredNotificationCount += 1;
      _lastIgnoredNotification = notification;
      _notifyIfActive();
      return;
    }

    _liveSequence += 1;
    final ParsedSmsTransaction liveTransaction = result.transaction!.copyWith(
      id: '${result.transaction!.id}_live_$_liveSequence',
    );
    final SmsValidationResult validation = validator.validate(
      liveTransaction,
      allowUnrecognizedBank: true,
    );

    if (!validation.isValid) {
      _ignoredNotificationCount += 1;
      _lastIgnoredNotification = notification;
      _notifyIfActive();
      return;
    }

    _liveTransactionIds.add(liveTransaction.id);
    _pendingTransactions.insert(
      0,
      PendingDetectedTransaction(
        notification: notification,
        transaction: liveTransaction,
        validationResult: validation,
      ),
    );
    unawaited(
      _notificationSource.showTransactionConfirmationNotification(
        liveTransaction,
      ),
    );
    _notifyIfActive();
  }

  void _handleConfirmationAction(SmsConfirmationNotificationAction action) {
    if (_isDisposed) {
      return;
    }

    final String transactionId = action.transactionId.trim();
    if (transactionId.isEmpty) {
      return;
    }

    switch (action.action) {
      case SmsConfirmationActionType.accept:
      case SmsConfirmationActionType.viewDetails:
        return;
      case SmsConfirmationActionType.dismiss:
        dismissPendingTransaction(transactionId);
      case SmsConfirmationActionType.review:
        PendingDetectedTransaction? target;
        for (final PendingDetectedTransaction item in _pendingTransactions) {
          if (item.transaction.id.trim() == transactionId) {
            target = item;
            break;
          }
        }
        if (target == null && action.transaction != null) {
          final ParsedSmsTransaction fallbackTx = action.transaction!;
          _liveTransactionIds.add(fallbackTx.id.trim());
          target = PendingDetectedTransaction(
            notification: IncomingSmsNotification(
              notificationKey: fallbackTx.id,
              packageName: 'com.example.finance_app',
              sender: fallbackTx.bankName,
              body: fallbackTx.rawSms,
              receivedAt: fallbackTx.occurredAt ?? DateTime.now(),
            ),
            transaction: fallbackTx,
            validationResult: validator.validate(
              fallbackTx,
              allowUnrecognizedBank: true,
            ),
          );
        }
        if (target != null) {
          _pendingReviewRequest = target;
          _notifyIfActive();
        }
    }
  }

  String _notificationFingerprint(IncomingSmsNotification notification) {
    final String? nativeFingerprint = notification.exactFingerprint?.trim();
    if (nativeFingerprint != null && nativeFingerprint.isNotEmpty) {
      return nativeFingerprint;
    }
    return '${notification.notificationKey.trim()}|'
        '${notification.effectiveTimestamp.millisecondsSinceEpoch}|'
        '${notification.body.trim()}';
  }

  bool _isDuplicate(ParsedSmsTransaction candidate) {
    final String candidateId = candidate.id.trim();
    return _confirmedTransactions.any(
      (ParsedSmsTransaction existing) => existing.id.trim() == candidateId,
    );
  }

  void _notifyIfActive() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(_incomingSubscription?.cancel());
    unawaited(_actionSubscription?.cancel());
    super.dispose();
  }
}
