import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/transaction_record.dart';

typedef TransactionIdGenerator = String Function();

/// State holder for viewing, filtering, creating, editing, and deleting
/// persisted ledger transactions while keeping dependent views synchronized.
class TransactionsViewModel extends ChangeNotifier {
  /// Creates a [TransactionsViewModel].
  TransactionsViewModel({
    required this._transactionRepository,
    this._onLedgerChanged,
    DateTime Function()? clock,
    this._idGenerator,
  }) : _clock = clock ?? DateTime.now;

  final TransactionRepository _transactionRepository;
  final FutureOr<void> Function()? _onLedgerChanged;
  final DateTime Function() _clock;
  final TransactionIdGenerator? _idGenerator;

  List<TransactionRecord> _allTransactions = const [];
  String? _selectedAccountId;
  TransactionCategory? _selectedCategory;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;
  String? _mutationErrorMessage;
  bool _isDisposed = false;
  int _loadEpoch = 0;
  int _idSequence = 0;

  /// All loaded transactions ordered newest-first.
  List<TransactionRecord> get allTransactions =>
      List.unmodifiable(_allTransactions);

  /// Loaded transactions filtered by [selectedAccountId] and
  /// [selectedCategory].
  List<TransactionRecord> get transactions {
    if (_selectedAccountId == null && _selectedCategory == null) {
      return List.unmodifiable(_allTransactions);
    }
    return _allTransactions
        .where((TransactionRecord tx) {
          if (_selectedAccountId != null &&
              tx.accountId != _selectedAccountId) {
            return false;
          }
          if (_selectedCategory != null && tx.category != _selectedCategory) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  /// Currently active account ID filter, or `null` for all accounts.
  String? get selectedAccountId => _selectedAccountId;

  /// Currently active category filter, or `null` for all categories.
  TransactionCategory? get selectedCategory => _selectedCategory;

  /// Whether at least one filter is currently active.
  bool get hasActiveFilters =>
      _selectedAccountId != null || _selectedCategory != null;

  /// Whether any persisted transactions exist before filtering.
  bool get hasTransactions => _allTransactions.isNotEmpty;

  /// Whether initial/reload fetch is currently running.
  bool get isLoading => _isLoading;

  /// Whether an add, edit, or delete mutation is currently running.
  bool get isSaving => _isSaving;

  /// Load failure message, if the most recent fetch failed.
  String? get errorMessage => _errorMessage;

  /// Whether the most recent load failed.
  bool get hasError => _errorMessage != null;

  /// Mutation error message from the last failed add/edit/delete operation.
  String? get mutationErrorMessage => _mutationErrorMessage;

  /// Whether the last mutation reported an error.
  bool get hasMutationError => _mutationErrorMessage != null;

  /// Loads all persisted transactions from [TransactionRepository].
  Future<void> loadTransactions() async {
    final int requestEpoch = ++_loadEpoch;
    _isLoading = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      final List<TransactionRecord> loaded = await _transactionRepository
          .getTransactions();
      if (_isDisposed || requestEpoch != _loadEpoch) {
        return;
      }
      _allTransactions = List.unmodifiable(loaded);
      _isLoading = false;
      _notifyIfActive();
    } catch (_) {
      if (_isDisposed || requestEpoch != _loadEpoch) {
        return;
      }
      _errorMessage = 'Failed to load transactions.';
      _isLoading = false;
      _notifyIfActive();
    }
  }

  /// Sets the account filter (`null` shows all accounts).
  void setAccountFilter(String? accountId) {
    final String? normalized = (accountId == null || accountId.trim().isEmpty)
        ? null
        : accountId;
    if (_selectedAccountId == normalized) {
      return;
    }
    _selectedAccountId = normalized;
    _notifyIfActive();
  }

  /// Sets the category filter (`null` shows all categories).
  void setCategoryFilter(TransactionCategory? category) {
    if (_selectedCategory == category) {
      return;
    }
    _selectedCategory = category;
    _notifyIfActive();
  }

  /// Clears both account and category filters.
  void clearFilters() {
    if (!hasActiveFilters) {
      return;
    }
    _selectedAccountId = null;
    _selectedCategory = null;
    _notifyIfActive();
  }

  /// Clears the last mutation error message.
  void clearMutationError() {
    if (_mutationErrorMessage == null) {
      return;
    }
    _mutationErrorMessage = null;
    _notifyIfActive();
  }

  /// Records a new manual transaction in integer minor units and refreshes
  /// dependent views.
  Future<bool> addTransaction({
    required Account account,
    required TransactionDirection transactionType,
    required int amountMinor,
    required String description,
    required TransactionCategory category,
    DateTime? occurredAt,
  }) async {
    final String trimmedDescription = description.trim();
    if (!_validateInputs(
      amountMinor: amountMinor,
      description: trimmedDescription,
    )) {
      return false;
    }
    if (_isSaving) {
      return false;
    }

    _isSaving = true;
    _mutationErrorMessage = null;
    _notifyIfActive();

    try {
      final DateTime now = _clock();
      final TransactionRecord record = TransactionRecord(
        id: _nextId(now),
        accountId: account.id,
        transactionType: transactionType,
        amountMinor: amountMinor,
        currency: account.currency.code,
        bankName: account.name,
        description: trimmedDescription,
        category: category,
        occurredAt: occurredAt ?? now,
        source: TransactionSource.manual,
        createdAt: now,
        updatedAt: now,
      );
      await _transactionRepository.recordTransaction(record);
      await _reloadAfterMutation();
      return true;
    } catch (_) {
      if (_isDisposed) {
        return false;
      }
      _mutationErrorMessage = 'Failed to save transaction.';
      _isSaving = false;
      _notifyIfActive();
      return false;
    }
  }

  /// Updates an existing [original] transaction while preserving its immutable
  /// provenance and SMS metadata (`id`, `source`, `pendingSmsId`,
  /// `smsDedupKey`, `accountReference`, `availableBalanceMinor`, `createdAt`).
  Future<bool> editTransaction({
    required TransactionRecord original,
    required Account account,
    required TransactionDirection transactionType,
    required int amountMinor,
    required String description,
    required TransactionCategory category,
    required DateTime occurredAt,
  }) async {
    final String trimmedDescription = description.trim();
    if (!_validateInputs(
      amountMinor: amountMinor,
      description: trimmedDescription,
    )) {
      return false;
    }
    if (original.isSmsImported) {
      if (account.isPhysicalCashWallet ||
          account.id != original.accountId ||
          account.currency.code != original.currency) {
        _mutationErrorMessage =
            'SMS-imported transactions must keep their assigned bank account.';
        _notifyIfActive();
        return false;
      }
      if (transactionType != original.transactionType) {
        _mutationErrorMessage = 'Transaction direction cannot be changed for SMS-imported transactions.';
        _notifyIfActive();
        return false;
      }
    }
    if (_isSaving) {
      return false;
    }

    _isSaving = true;
    _mutationErrorMessage = null;
    _notifyIfActive();

    try {
      final DateTime now = _clock();
      final TransactionRecord updated;
      if (original.isSmsImported) {
        updated = original.copyWith(
          amountMinor: amountMinor,
          description: trimmedDescription,
          occurredAt: occurredAt,
          updatedAt: now,
        );
      } else {
        final bool accountChanged = original.accountId != account.id;
        updated = original.copyWith(
          accountId: account.id,
          transactionType: transactionType,
          amountMinor: amountMinor,
          currency: account.currency.code,
          bankName: accountChanged ? account.name : original.bankName,
          description: trimmedDescription,
          category: category,
          occurredAt: occurredAt,
          updatedAt: now,
        );
      }
      await _transactionRepository.updateTransaction(updated);
      await _reloadAfterMutation();
      return true;
    } catch (_) {
      if (_isDisposed) {
        return false;
      }
      _mutationErrorMessage = 'Failed to update transaction.';
      _isSaving = false;
      _notifyIfActive();
      return false;
    }
  }

  /// Deletes the persisted transaction with [id] and refreshes dependent views.
  Future<bool> deleteTransaction(String id) async {
    final String trimmedId = id.trim();
    if (trimmedId.isEmpty) {
      _mutationErrorMessage = 'Transaction ID must not be empty.';
      _notifyIfActive();
      return false;
    }
    if (_isSaving) {
      return false;
    }

    _isSaving = true;
    _mutationErrorMessage = null;
    _notifyIfActive();

    try {
      await _transactionRepository.deleteTransaction(trimmedId);
      await _reloadAfterMutation();
      return true;
    } catch (_) {
      if (_isDisposed) {
        return false;
      }
      _mutationErrorMessage = 'Failed to delete transaction.';
      _isSaving = false;
      _notifyIfActive();
      return false;
    }
  }

  bool _validateInputs({
    required int amountMinor,
    required String description,
  }) {
    if (amountMinor <= 0) {
      _mutationErrorMessage = 'Amount must be greater than zero.';
      _notifyIfActive();
      return false;
    }
    if (description.isEmpty) {
      _mutationErrorMessage = 'Description must not be empty.';
      _notifyIfActive();
      return false;
    }
    return true;
  }

  Future<void> _reloadAfterMutation() async {
    final int requestEpoch = ++_loadEpoch;
    final List<TransactionRecord> loaded = await _transactionRepository
        .getTransactions();
    if (_isDisposed) {
      return;
    }
    if (requestEpoch == _loadEpoch) {
      _allTransactions = List.unmodifiable(loaded);
      _errorMessage = null;
      _isLoading = false;
    }
    _isSaving = false;
    _notifyIfActive();
    await _onLedgerChanged?.call();
  }

  String _nextId(DateTime now) {
    final TransactionIdGenerator? generator = _idGenerator;
    if (generator != null) {
      return generator();
    }
    return 'tx_${now.microsecondsSinceEpoch}_${++_idSequence}';
  }

  void _notifyIfActive() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
