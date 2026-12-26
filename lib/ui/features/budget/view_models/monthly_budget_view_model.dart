import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/database/default_categories.dart';
import '../../../../data/repositories/account_repository.dart';
import '../../../../data/repositories/budget_repository.dart';
import '../../../../data/repositories/category_repository.dart';
import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/budget_template.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/monthly_budget_summary.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../core/formatters/money_formatter.dart';

/// State holder for Dhare's Monthly Budget Setup and Progress views.
///
/// Aggregates persisted income/expense transactions from
/// [TransactionRepository], database-backed categories from
/// [CategoryRepository], and per-month budget plans (monthly income, variable
/// category allocations, and fixed monthly bills) from [BudgetRepository] for
/// the currently selected calendar month (`YYYY-MM`).
class MonthlyBudgetViewModel extends ChangeNotifier {
  /// Creates a [MonthlyBudgetViewModel].
  ///
  /// When [budgetRepository] is provided, monthly income, category
  /// allocations, and fixed monthly bills are persisted per `'YYYY-MM'` month
  /// in Drift/SQLite and new unconfigured months start cleanly empty.
  /// When [budgetRepository] is omitted (legacy in-memory tests), falls back
  /// to [BudgetAllocationDefaults].
  MonthlyBudgetViewModel({
    required this._transactionRepository,
    this._categoryRepository,
    this._accountRepository,
    BudgetRepository? budgetRepository,
    Map<String, int>? categoryAllocationsMinor,
    List<FixedBillBudgetItem>? initialFixedBills,
    DateTime Function()? clock,
  }) : _budgetRepository = budgetRepository,
       _categoryAllocationsMinor = Map<String, int>.of(
         categoryAllocationsMinor ??
             (budgetRepository != null
                 ? const <String, int>{}
                 : BudgetAllocationDefaults.defaultMonthlyCategoryLimitsMinor),
       ),
       _fixedBills = List<FixedBillBudgetItem>.of(
         initialFixedBills ??
             (budgetRepository != null
                 ? const <FixedBillBudgetItem>[]
                 : BudgetAllocationDefaults.defaultFixedBills),
       ),
       _clock = clock ?? DateTime.now,
       _selectedMonth = _normalizeMonth((clock ?? DateTime.now)()),
       _categories = List<CategoryItem>.unmodifiable(defaultSeedCategories);

  final TransactionRepository _transactionRepository;
  final CategoryRepository? _categoryRepository;
  final AccountRepository? _accountRepository;
  final BudgetRepository? _budgetRepository;
  final Map<String, int> _categoryAllocationsMinor;
  final List<FixedBillBudgetItem> _fixedBills;
  final DateTime Function() _clock;

  StreamSubscription<List<CategoryItem>>? _categoriesSubscription;

  DateTime _selectedMonth;
  Currency _currency = Currency.lkr;
  int? _plannedMonthlyIncomeMinor;
  List<CategoryItem> _categories;
  List<TransactionRecord> _allTransactions = const [];
  bool _isLoading = true;
  String? _errorMessage;
  String? _persistenceErrorMessage;
  bool _isDisposed = false;
  int _loadEpoch = 0;
  int _monthLoadEpoch = 0;
  Future<void> _pendingWrite = Future<void>.value();

  /// First day of the currently selected calendar month.
  DateTime get selectedMonth => _selectedMonth;

  /// Canonical `'YYYY-MM'` identifier for [selectedMonth].
  String get selectedMonthKey => budgetMonthKeyFromDate(_selectedMonth);

  /// Latest persistence error message from an async save, or `null` when clean.
  String? get persistenceErrorMessage => _persistenceErrorMessage;

  /// Awaits all queued asynchronous persistence writes for the current session.
  Future<void> waitForPendingSaves() => _pendingWrite;

  /// Whether initial or refresh loading is currently in progress.
  bool get isLoading => _isLoading;

  /// Latest load error message, or `null` when healthy.
  String? get errorMessage => _errorMessage;

  /// Whether the most recent load failed.
  bool get hasError => _errorMessage != null;

  /// Display currency derived from the user's primary account (defaults to LKR).
  Currency get currency => _currency;

  /// Computed monthly budget overview and per-category progress for
  /// [selectedMonth].
  MonthlyBudgetSummary get summary => _buildSummary();

  /// Fixed monthly bill items displayed on the Budget Setup screen.
  List<FixedBillBudgetItem> get fixedBills => List.unmodifiable(_fixedBills);

  /// Sum of all fixed monthly bill amounts in integer minor units.
  int get totalFixedBillsMinor => _fixedBills.fold<int>(
    0,
    (int sum, FixedBillBudgetItem bill) => sum + bill.amountMinor,
  );

  /// Variable expense categories displayed on the Budget Setup screen.
  List<CategoryBudgetProgress> get variableExpenseBudgets => summary.categories;

  /// Validation message shown when a user attempts to allocate budget amounts
  /// before entering a valid positive monthly income.
  static const String missingMonthlyIncomeMessage =
      'Please enter a valid monthly income before allocating budget amounts.';

  /// Validation message shown when remaining allocatable income is zero and
  /// a user attempts to allocate a positive amount.
  static const String insufficientAvailableBalanceMessage =
      'Insufficient available balance. You have no remaining amount to allocate.';

  /// Sum of assigned limits across variable expense categories (including
  /// savings, investments, and debt repayments) in integer minor units.
  int get variableAssignedMinor => summary.variableAssignedMinor;

  /// Sum of all allocated variable expense budgets and fixed monthly bills
  /// in integer minor units (unified Total Assigned across Setup & Progress).
  int get totalAllocatedMinor => summary.totalAssignedMinor;

  /// Effective monthly income in minor units used for allocation calculations.
  ///
  /// Uses the user's explicit Budget Setup income when set; otherwise uses
  /// persisted monthly credit transactions from [summary].
  int get effectiveMonthlyIncomeMinor =>
      _plannedMonthlyIncomeMinor ?? summary.totalIncomeMinor;

  /// Whether a valid positive monthly income is currently configured.
  bool get hasValidMonthlyIncome => effectiveMonthlyIncomeMinor > 0;

  /// Remaining income available to allocate in integer minor units.
  ///
  /// Uses the exact unified [MonthlyBudgetSummary.unassignedMinor] calculation:
  /// `0` when [hasValidMonthlyIncome] is `false` (paired with
  /// [ZeroBasedBudgetState.needsIncome]), otherwise the exact signed difference
  /// `effectiveMonthlyIncomeMinor - totalAllocatedMinor` without clamping
  /// over-allocation to zero.
  int get remainingToAllocateMinor => summary.unassignedMinor;

  /// Explicit zero-based budgeting readiness state for the selected month.
  ZeroBasedBudgetState get zeroBasedBudgetState => summary.zeroBasedBudgetState;

  /// Whether the selected month is strictly zero-based balanced
  /// (`hasValidMonthlyIncome && totalAllocatedMinor == effectiveMonthlyIncomeMinor`).
  bool get isZeroBasedBalanced => summary.isZeroBasedBalanced;

  /// Validates whether the current budget satisfies strict zero-based
  /// completion (`Monthly Income == Total Assigned`).
  ///
  /// Returns `null` when balanced, or a user-facing explanation of why the
  /// budget cannot yet be finalized.
  String? validateZeroBasedCompletion() {
    return switch (zeroBasedBudgetState) {
      ZeroBasedBudgetState.needsIncome => missingMonthlyIncomeMessage,
      ZeroBasedBudgetState.underAllocated =>
        'Assign the remaining '
            '${MoneyFormatter.formatWithCodeMinor(remainingToAllocateMinor, _currency)} '
            'to reach a zero-based budget.',
      ZeroBasedBudgetState.overAllocated =>
        'Budget is over-allocated by '
            '${MoneyFormatter.formatWithCodeMinor(remainingToAllocateMinor.abs(), _currency)}. '
            'Reduce allocations or increase monthly income.',
      ZeroBasedBudgetState.balanced => null,
    };
  }

  static final RegExp _strictNumericAmountPattern = RegExp(
    r'^[0-9,]+(?:\.[0-9]*)?$',
  );

  /// Validates a user-entered monthly income string.
  ///
  /// Accepts positive numeric input only (digits, optional valid grouping
  /// commas, and optional decimal digits up to [Currency.decimalDigits]).
  /// Rejects blank input, negative signs, alphabetic characters, invalid
  /// symbols, zero, and values lower than [totalAllocatedMinor].
  String? validateMonthlyIncomeText(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Monthly income is required.';
    }
    if (trimmed.startsWith('-')) {
      return 'Monthly income must be greater than 0.';
    }
    if (!_strictNumericAmountPattern.hasMatch(trimmed)) {
      return 'Enter a valid numeric amount (numbers and decimals only).';
    }
    final int? parsed = _currency.tryParseMinorUnits(trimmed);
    if (parsed == null) {
      return 'Enter a valid numeric amount '
          '(up to ${_currency.decimalDigits} decimal places).';
    }
    if (parsed <= 0) {
      return 'Monthly income must be greater than 0.';
    }
    if (parsed < totalAllocatedMinor) {
      return 'Monthly income cannot be less than total allocations '
          '(${MoneyFormatter.formatWithCodeMinor(totalAllocatedMinor, _currency)}).';
    }
    return null;
  }

  /// Updates the planned monthly income from a raw user-entered string.
  ///
  /// Validates strictly using integer minor units and rejects invalid,
  /// non-positive, or under-allocated values without mutating state.
  /// Returns `null` when valid, or a user-facing validation error message.
  String? updatePlannedMonthlyIncomeFromText(String raw) {
    final String? error = validateMonthlyIncomeText(raw);
    if (error != null) {
      return error;
    }
    final int parsed = _currency.tryParseMinorUnits(raw.trim())!;
    if (_plannedMonthlyIncomeMinor != parsed) {
      _plannedMonthlyIncomeMinor = parsed;
      _notifyIfActive();
      final int year = _selectedMonth.year;
      final int month = _selectedMonth.month;
      final Currency currency = _currency;
      _enqueuePersistence((BudgetRepository repo) {
        return repo.saveMonthlyIncome(
          year: year,
          month: month,
          currency: currency,
          incomeMinor: parsed,
        );
      });
    }
    return null;
  }

  /// Updates a variable expense category's monthly cap from raw user input.
  ///
  /// Returns `null` when valid, or a user-facing validation error message.
  String? updateCategoryAllocationFromText(String categoryId, String raw) {
    final int? parsed = _parseNonNegativeMinor(raw);
    if (parsed == null) {
      return 'Enter a valid non-negative amount.';
    }
    final int currentAssigned = _assignedLimitForCategory(categoryId);
    if (parsed > currentAssigned) {
      if (!hasValidMonthlyIncome) {
        return missingMonthlyIncomeMessage;
      }
      final int maxAvailable = maxAllocatableForCategoryMinor(categoryId);
      if (parsed > maxAvailable) {
        return _exceedsRemainingMessage(maxAvailable);
      }
    }
    if (_categoryAllocationsMinor[categoryId] != parsed) {
      _categoryAllocationsMinor[categoryId] = parsed;
      _notifyIfActive();
      final int year = _selectedMonth.year;
      final int month = _selectedMonth.month;
      final Currency currency = _currency;
      _enqueuePersistence((BudgetRepository repo) {
        return repo.upsertCategoryAllocation(
          year: year,
          month: month,
          currency: currency,
          categoryId: categoryId,
          assignedMinor: parsed,
        );
      });
    }
    return null;
  }

  static const int _maxFixedBillNameLength = 40;
  static const int _maxFixedBillBillerLength = 50;

  /// Updates a fixed monthly bill's amount from raw user input.
  ///
  /// Prevents increasing a fixed bill above the remaining allocatable income
  /// while always allowing reductions.
  /// Returns `null` when valid, or a user-facing validation error message.
  String? updateFixedBillAmountFromText(String billId, String raw) {
    final int? parsed = _parseNonNegativeMinor(raw);
    if (parsed == null) {
      return 'Enter a valid non-negative amount.';
    }
    final int index = _fixedBills.indexWhere(
      (FixedBillBudgetItem item) => item.id == billId,
    );
    if (index < 0) {
      return 'Fixed bill not found.';
    }
    final int currentAmount = _fixedBills[index].amountMinor;
    if (parsed > currentAmount) {
      if (!hasValidMonthlyIncome) {
        return missingMonthlyIncomeMessage;
      }
      final int maxAvailable = remainingToAllocateMinor + currentAmount;
      if (parsed > maxAvailable) {
        return _exceedsRemainingMessage(maxAvailable);
      }
    }
    if (currentAmount != parsed) {
      final FixedBillBudgetItem updated = _fixedBills[index].copyWith(
        amountMinor: parsed,
      );
      _fixedBills[index] = updated;
      _notifyIfActive();
      final int year = _selectedMonth.year;
      final int month = _selectedMonth.month;
      final Currency currency = _currency;
      _enqueuePersistence((BudgetRepository repo) {
        return repo.upsertFixedBill(
          year: year,
          month: month,
          currency: currency,
          bill: updated,
          sortOrder: index,
        );
      });
    }
    return null;
  }

  /// Deletes a fixed monthly bill for the currently selected month and removes
  /// it from [BudgetRepository] when configured.
  ///
  /// Returns `null` on success, or an error message if not found or failed.
  Future<String?> deleteFixedBill(String billId) async {
    final int index = _fixedBills.indexWhere(
      (FixedBillBudgetItem item) => item.id == billId,
    );
    if (index < 0) {
      return 'Fixed bill not found.';
    }
    final int year = _selectedMonth.year;
    final int month = _selectedMonth.month;
    try {
      await _pendingWrite;
      if (_budgetRepository != null) {
        await _budgetRepository.deleteFixedBill(
          year: year,
          month: month,
          billId: billId,
        );
      }
    } catch (_) {
      return 'Could not delete fixed bill. Please try again.';
    }
    if (_isDisposed) {
      return null;
    }
    if (_selectedMonth.year == year && _selectedMonth.month == month) {
      _fixedBills.removeWhere((FixedBillBudgetItem item) => item.id == billId);
      _notifyIfActive();
    }
    return null;
  }

  /// Validates a proposed fixed bill name.
  ///
  /// Rejects blank names, excessively long names, and case-insensitive
  /// duplicates of existing fixed bills.
  String? validateNewFixedBillName(String rawName) {
    final String trimmed = rawName.trim();
    if (trimmed.isEmpty) {
      return 'Bill name is required.';
    }
    if (trimmed.length > _maxFixedBillNameLength) {
      return 'Bill name must be $_maxFixedBillNameLength characters or fewer.';
    }
    final String normalized = trimmed.toLowerCase();
    final bool exists = _fixedBills.any(
      (FixedBillBudgetItem bill) =>
          bill.name.trim().toLowerCase() == normalized,
    );
    if (exists) {
      return 'A fixed bill named "$trimmed" already exists.';
    }
    return null;
  }

  /// Validates an optional biller/provider name for a new fixed bill.
  String? validateNewFixedBillBillerName(String rawBiller) {
    final String trimmed = rawBiller.trim();
    if (trimmed.length > _maxFixedBillBillerLength) {
      return 'Biller name must be $_maxFixedBillBillerLength characters or fewer.';
    }
    return null;
  }

  /// Validates a required positive monthly amount for a new fixed bill,
  /// ensuring a valid monthly income exists and the resulting total allocation
  /// never exceeds monthly income.
  String? validateNewFixedBillAmountText(String rawAmount) {
    final String? formatError = _validateNonNegativeAmountSyntax(
      rawAmount,
      emptyMessage: 'Monthly amount is required.',
    );
    if (formatError != null) {
      return formatError;
    }
    final int parsed = parseRequiredNonNegativeMinor(rawAmount)!;
    if (parsed == 0) {
      return 'Monthly amount must be greater than 0.';
    }
    if (!hasValidMonthlyIncome) {
      return missingMonthlyIncomeMessage;
    }
    if (parsed > remainingToAllocateMinor) {
      return _exceedsRemainingMessage(remainingToAllocateMinor);
    }
    return null;
  }

  /// Adds a new fixed monthly bill for the selected month, updates
  /// [totalFixedBillsMinor] and [remainingToAllocateMinor] immediately, and
  /// persists the entry via [BudgetRepository] when configured.
  AddFixedBillResult addFixedBill({
    required String name,
    String billerName = '',
    required String rawAmount,
    required int dueDayOfMonth,
    required FixedBillCategoryPreset categoryPreset,
  }) {
    final String? nameError = validateNewFixedBillName(name);
    if (nameError != null) {
      return AddFixedBillResult.failure(nameError);
    }
    final String? billerError = validateNewFixedBillBillerName(billerName);
    if (billerError != null) {
      return AddFixedBillResult.failure(billerError);
    }
    final String? amountError = validateNewFixedBillAmountText(rawAmount);
    if (amountError != null) {
      return AddFixedBillResult.failure(amountError);
    }
    if (dueDayOfMonth < FixedBillPresets.minDueDayOfMonth ||
        dueDayOfMonth > FixedBillPresets.maxDueDayOfMonth) {
      return const AddFixedBillResult.failure(
        'Due date must be between day 1 and day 31.',
      );
    }

    final int amountMinor = parseRequiredNonNegativeMinor(rawAmount)!;
    final String trimmedName = name.trim();
    final FixedBillBudgetItem newBill = FixedBillBudgetItem(
      id: _generateUniqueFixedBillId(trimmedName),
      name: trimmedName,
      billerName: billerName.trim(),
      dueDayOfMonth: dueDayOfMonth,
      categoryLabel: categoryPreset.label,
      iconName: categoryPreset.iconName,
      colorHex: categoryPreset.colorHex,
      badgeBackgroundHex: categoryPreset.badgeBackgroundHex,
      iconColorHex: categoryPreset.iconColorHex,
      amountMinor: amountMinor,
    );

    _fixedBills.add(newBill);
    final int sortOrder = _fixedBills.length - 1;
    final int year = _selectedMonth.year;
    final int month = _selectedMonth.month;
    final Currency currency = _currency;
    _enqueuePersistence((BudgetRepository repo) {
      return repo.upsertFixedBill(
        year: year,
        month: month,
        currency: currency,
        bill: newBill,
        sortOrder: sortOrder,
      );
    });
    _notifyIfActive();
    return AddFixedBillResult.success(newBill);
  }

  String _generateUniqueFixedBillId(String trimmedName) {
    final String baseSlug = trimmedName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final String prefix = baseSlug.isEmpty ? 'custom_bill' : baseSlug;
    String candidate = 'fixed_$prefix';
    int suffix = 2;
    while (_fixedBills.any((FixedBillBudgetItem b) => b.id == candidate)) {
      candidate = 'fixed_${prefix}_$suffix';
      suffix++;
    }
    return candidate;
  }

  int? _parseNonNegativeMinor(String raw) {
    final String stripped = _stripCurrencyPrefix(raw);
    if (stripped.isEmpty) {
      return 0;
    }
    final int? parsed = _currency.tryParseMinorUnits(stripped);
    if (parsed == null || parsed < 0) {
      return null;
    }
    return parsed;
  }

  /// Validates a proposed variable budget category name.
  ///
  /// Rejects blank names, excessively long names, and case-insensitive
  /// duplicates of existing expense categories. When editing an existing
  /// category, pass [excludingCategoryId] so the category's own name is
  /// allowed.
  String? validateNewCategoryName(
    String rawName, {
    String? excludingCategoryId,
  }) {
    final String trimmed = rawName.trim();
    if (trimmed.isEmpty) {
      return 'Category name is required.';
    }
    if (trimmed.length > 40) {
      return 'Category name must be 40 characters or fewer.';
    }
    final String normalized = trimmed.toLowerCase();
    final bool exists = _categories.any(
      (CategoryItem c) =>
          c.type == TransactionType.expense &&
          c.id != excludingCategoryId &&
          c.name.trim().toLowerCase() == normalized,
    );
    if (exists) {
      return 'A budget category named "$trimmed" already exists.';
    }
    return null;
  }

  /// Maximum monthly allocation in minor units available for [categoryId]
  /// without exceeding [effectiveMonthlyIncomeMinor].
  ///
  /// Returns `0` when [hasValidMonthlyIncome] is `false`; otherwise equals
  /// `remainingToAllocateMinor + currentAssignedMinor`.
  int maxAllocatableForCategoryMinor(String categoryId) {
    if (!hasValidMonthlyIncome) {
      return 0;
    }
    final int currentAssigned = _assignedLimitForCategory(categoryId);
    return remainingToAllocateMinor + currentAssigned;
  }

  /// Validates the edited monthly allocation for an existing category.
  ///
  /// Enforces required non-negative monetary input and prevents increasing the
  /// allocation above [maxAllocatableForCategoryMinor]. Reducing an existing
  /// category's allocation is always permitted.
  String? validateEditedCategoryAmountText(
    String categoryId,
    String rawAmount,
  ) {
    final String? formatError = _validateNonNegativeAmountSyntax(
      rawAmount,
      emptyMessage: 'Assigned amount is required.',
    );
    if (formatError != null) {
      return formatError;
    }
    final int parsed = parseRequiredNonNegativeMinor(rawAmount)!;
    final int currentAssigned = _assignedLimitForCategory(categoryId);
    if (parsed > currentAssigned) {
      if (!hasValidMonthlyIncome) {
        return missingMonthlyIncomeMessage;
      }
      final int maxAvailable = maxAllocatableForCategoryMinor(categoryId);
      if (parsed > maxAvailable) {
        return _exceedsRemainingMessage(maxAvailable);
      }
    }
    return null;
  }

  /// Updates an existing variable expense budget category and its monthly
  /// allocation, persisting changes via [CategoryRepository] when available.
  Future<CreateBudgetCategoryResult> updateBudgetCategory({
    required String categoryId,
    required String name,
    required BudgetCategoryGroup group,
    required String iconName,
    required BudgetCategoryColorOption colorOption,
    required String rawAssignedAmount,
  }) async {
    final int existingIndex = _categories.indexWhere(
      (CategoryItem c) => c.id == categoryId,
    );
    if (existingIndex < 0) {
      return const CreateBudgetCategoryResult.failure(
        'Budget category not found.',
      );
    }

    final String? nameError = validateNewCategoryName(
      name,
      excludingCategoryId: categoryId,
    );
    if (nameError != null) {
      return CreateBudgetCategoryResult.failure(nameError);
    }

    final String? amountError = validateEditedCategoryAmountText(
      categoryId,
      rawAssignedAmount,
    );
    if (amountError != null) {
      return CreateBudgetCategoryResult.failure(amountError);
    }
    final int assignedMinor = parseRequiredNonNegativeMinor(rawAssignedAmount)!;

    final CategoryItem existing = _categories[existingIndex];
    final CategoryItem updated = CategoryItem(
      id: existing.id,
      name: name.trim(),
      subtitle: group.label,
      iconName: iconName,
      colorHex: colorOption.colorHex,
      badgeBackgroundHex: colorOption.badgeBackgroundHex,
      iconColorHex: colorOption.iconColorHex,
      type: existing.type,
      sortOrder: existing.sortOrder,
    );

    final int year = _selectedMonth.year;
    final int month = _selectedMonth.month;
    final Currency currency = _currency;
    try {
      await _pendingWrite;
      if (_categoryRepository != null) {
        await _categoryRepository.addCategory(updated);
      }
      if (_budgetRepository != null) {
        await _budgetRepository.upsertCategoryAllocation(
          year: year,
          month: month,
          currency: currency,
          categoryId: updated.id,
          assignedMinor: assignedMinor,
        );
      }
    } catch (_) {
      return const CreateBudgetCategoryResult.failure(
        'Could not update category. Please try again.',
      );
    }

    if (_isDisposed) {
      return CreateBudgetCategoryResult.success(updated);
    }

    if (_selectedMonth.year == year && _selectedMonth.month == month) {
      _categoryAllocationsMinor[updated.id] = assignedMinor;
    }
    final List<CategoryItem> nextCategories = List<CategoryItem>.of(
      _categories,
    );
    final int refreshedIndex = nextCategories.indexWhere(
      (CategoryItem c) => c.id == updated.id,
    );
    if (refreshedIndex >= 0) {
      nextCategories[refreshedIndex] = updated;
    } else {
      nextCategories.add(updated);
    }
    _categories = List<CategoryItem>.unmodifiable(nextCategories);
    _notifyIfActive();
    return CreateBudgetCategoryResult.success(updated);
  }

  /// Deletes a variable expense budget category and clears its allocation.
  ///
  /// Returns `null` on success, or a user-facing error message on failure.
  Future<String?> deleteBudgetCategory(String categoryId) async {
    final bool exists = _categories.any((CategoryItem c) => c.id == categoryId);
    if (!exists) {
      return 'Budget category not found.';
    }
    final int year = _selectedMonth.year;
    final int month = _selectedMonth.month;
    try {
      await _pendingWrite;
      if (_categoryRepository != null) {
        await _categoryRepository.deleteCategory(categoryId);
      }
      if (_budgetRepository != null) {
        await _budgetRepository.deleteCategoryAllocation(
          year: year,
          month: month,
          categoryId: categoryId,
        );
      }
    } catch (_) {
      return 'Could not delete category. Please try again.';
    }

    if (_isDisposed) {
      return null;
    }

    if (_selectedMonth.year == year && _selectedMonth.month == month) {
      _categoryAllocationsMinor.remove(categoryId);
    }
    _categories = List<CategoryItem>.unmodifiable(
      _categories.where((CategoryItem c) => c.id != categoryId),
    );
    _notifyIfActive();
    return null;
  }

  /// Applies [template] non-destructively to the user's budget:
  /// - Preserves all existing categories (names, icons, colours, identity, and
  ///   assigned amounts), all fixed monthly bills, and monthly income.
  /// - Skips template categories that already exist (matching by ID or
  ///   case-insensitive name) so duplicates are never created.
  /// - Adds missing template categories via [CategoryRepository] with an
  ///   initial assigned amount of `0` (`LKR 0`), leaving [totalAllocatedMinor]
  ///   and [remainingToAllocateMinor] unchanged so the user can assign amounts
  ///   later.
  ///
  /// Template preview amounts are illustrative examples only and are never
  /// applied as actual budget allocations.
  ///
  /// Returns `null` on success, or a user-facing error message on repository
  /// failure.
  Future<String?> applyBudgetTemplate(BudgetTemplate template) async {
    final List<CategoryItem> existingExpenseCategories = _categories
        .where((CategoryItem c) => c.type == TransactionType.expense)
        .toList(growable: false);

    final Set<String> existingIds = existingExpenseCategories
        .map((CategoryItem c) => c.id)
        .toSet();
    final Set<String> existingLowerNames = existingExpenseCategories
        .map((CategoryItem c) => c.name.trim().toLowerCase())
        .toSet();

    final List<BudgetTemplateCategory> missingTemplateCategories =
        <BudgetTemplateCategory>[
          for (final BudgetTemplateCategory tplCat in template.categories)
            if (!existingIds.contains(tplCat.id) &&
                !existingLowerNames.contains(tplCat.name.trim().toLowerCase()))
              tplCat,
        ];

    int nextSortOrder =
        _categories.fold<int>(
          -1,
          (int maxOrder, CategoryItem item) =>
              item.sortOrder > maxOrder ? item.sortOrder : maxOrder,
        ) +
        1;

    final List<CategoryItem> newExpenseCategories = <CategoryItem>[
      for (final BudgetTemplateCategory tplCat in missingTemplateCategories)
        tplCat.toCategoryItem(sortOrder: nextSortOrder++),
    ];

    final int year = _selectedMonth.year;
    final int month = _selectedMonth.month;
    final Currency currency = _currency;
    try {
      await _pendingWrite;
      if (_categoryRepository != null) {
        for (final CategoryItem created in newExpenseCategories) {
          await _categoryRepository.addCategory(created);
        }
      }
      if (_budgetRepository != null) {
        for (final CategoryItem created in newExpenseCategories) {
          await _budgetRepository.upsertCategoryAllocation(
            year: year,
            month: month,
            currency: currency,
            categoryId: created.id,
            assignedMinor: 0,
          );
        }
      }
    } catch (_) {
      return 'Could not apply budget template. Please try again.';
    }

    if (_isDisposed) {
      return null;
    }

    if (_selectedMonth.year == year && _selectedMonth.month == month) {
      for (final CategoryItem created in newExpenseCategories) {
        _categoryAllocationsMinor[created.id] = 0;
      }
    }
    if (newExpenseCategories.isNotEmpty) {
      final Set<String> currentIds = _categories
          .map((CategoryItem c) => c.id)
          .toSet();
      final List<CategoryItem> toAppend = newExpenseCategories
          .where((CategoryItem c) => !currentIds.contains(c.id))
          .toList(growable: false);
      if (toAppend.isNotEmpty) {
        _categories = List<CategoryItem>.unmodifiable(<CategoryItem>[
          ..._categories,
          ...toAppend,
        ]);
      }
    }
    _notifyIfActive();
    return null;
  }

  /// Validates a required monetary input for a new budget category and ensures
  /// a valid monthly income is set and the resulting total allocation does not
  /// exceed monthly income.
  ///
  /// Returns `null` when valid, or a user-facing error message.
  String? validateNewCategoryAmountText(String rawAmount) {
    final String? formatError = _validateNonNegativeAmountSyntax(
      rawAmount,
      emptyMessage: 'Assigned amount is required.',
    );
    if (formatError != null) {
      return formatError;
    }
    if (!hasValidMonthlyIncome) {
      return missingMonthlyIncomeMessage;
    }
    final int parsed = parseRequiredNonNegativeMinor(rawAmount)!;
    if (parsed > remainingToAllocateMinor) {
      return _exceedsRemainingMessage(remainingToAllocateMinor);
    }
    return null;
  }

  String? _validateNonNegativeAmountSyntax(
    String rawAmount, {
    required String emptyMessage,
  }) {
    final String stripped = _stripCurrencyPrefix(rawAmount);
    if (stripped.isEmpty) {
      return emptyMessage;
    }
    final int? parsed = _currency.tryParseMinorUnits(stripped);
    if (parsed == null || parsed < 0) {
      return 'Enter a valid non-negative amount.';
    }
    return null;
  }

  String _exceedsRemainingMessage(int maxAvailableMinor) {
    if (!hasValidMonthlyIncome) {
      return missingMonthlyIncomeMessage;
    }
    if (maxAvailableMinor <= 0) {
      return insufficientAvailableBalanceMessage;
    }
    return 'Exceeds available allocation '
        '(max ${MoneyFormatter.formatWithCodeMinor(maxAvailableMinor, _currency)}).';
  }

  /// Parses a required monetary input into non-negative minor units, or `null`
  /// when empty or invalid.
  int? parseRequiredNonNegativeMinor(String rawAmount) {
    final String stripped = _stripCurrencyPrefix(rawAmount);
    if (stripped.isEmpty) {
      return null;
    }
    final int? parsed = _currency.tryParseMinorUnits(stripped);
    if (parsed == null || parsed < 0) {
      return null;
    }
    return parsed;
  }

  /// Creates and persists a new variable expense budget category, records its
  /// initial monthly allocation, and updates listeners immediately.
  Future<CreateBudgetCategoryResult> createBudgetCategory({
    required String name,
    required BudgetCategoryGroup group,
    required String iconName,
    required BudgetCategoryColorOption colorOption,
    required String rawAssignedAmount,
  }) async {
    final String? nameError = validateNewCategoryName(name);
    if (nameError != null) {
      return CreateBudgetCategoryResult.failure(nameError);
    }

    final String? amountError = validateNewCategoryAmountText(
      rawAssignedAmount,
    );
    if (amountError != null) {
      return CreateBudgetCategoryResult.failure(amountError);
    }
    final int assignedMinor = parseRequiredNonNegativeMinor(rawAssignedAmount)!;

    final String trimmedName = name.trim();
    final String id = _generateUniqueCategoryId(trimmedName);
    final int nextSortOrder =
        _categories.fold<int>(
          -1,
          (int maxOrder, CategoryItem item) =>
              item.sortOrder > maxOrder ? item.sortOrder : maxOrder,
        ) +
        1;

    final CategoryItem newCategory = CategoryItem(
      id: id,
      name: trimmedName,
      subtitle: group.label,
      iconName: iconName,
      colorHex: colorOption.colorHex,
      badgeBackgroundHex: colorOption.badgeBackgroundHex,
      iconColorHex: colorOption.iconColorHex,
      type: TransactionType.expense,
      sortOrder: nextSortOrder,
    );

    final int year = _selectedMonth.year;
    final int month = _selectedMonth.month;
    final Currency currency = _currency;
    try {
      await _pendingWrite;
      if (_categoryRepository != null) {
        await _categoryRepository.addCategory(newCategory);
      }
      if (_budgetRepository != null) {
        await _budgetRepository.upsertCategoryAllocation(
          year: year,
          month: month,
          currency: currency,
          categoryId: newCategory.id,
          assignedMinor: assignedMinor,
        );
      }
    } catch (_) {
      return const CreateBudgetCategoryResult.failure(
        'Could not save category. Please try again.',
      );
    }

    if (_isDisposed) {
      return CreateBudgetCategoryResult.success(newCategory);
    }

    if (_selectedMonth.year == year && _selectedMonth.month == month) {
      _categoryAllocationsMinor[newCategory.id] = assignedMinor;
    }
    if (!_categories.any((CategoryItem c) => c.id == newCategory.id)) {
      _categories = List<CategoryItem>.unmodifiable(<CategoryItem>[
        ..._categories,
        newCategory,
      ]);
    }
    _notifyIfActive();
    return CreateBudgetCategoryResult.success(newCategory);
  }

  String _stripCurrencyPrefix(String raw) {
    return raw
        .trim()
        .replaceFirst(
          RegExp(r'^(?:LKR|USD|EUR|GBP|Rs\.?|\$|€|£)\s*', caseSensitive: false),
          '',
        )
        .trim();
  }

  String _generateUniqueCategoryId(String trimmedName) {
    final String baseSlug = trimmedName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final String prefix = baseSlug.isEmpty ? 'custom_category' : baseSlug;
    String candidate = 'budget_$prefix';
    int suffix = 2;
    while (_categories.any((CategoryItem c) => c.id == candidate)) {
      candidate = 'budget_${prefix}_$suffix';
      suffix++;
    }
    return candidate;
  }

  /// Loads persisted accounts, categories, transactions, and the selected
  /// month's persisted budget plan (when [BudgetRepository] is configured),
  /// and subscribes to live category updates.
  Future<void> loadBudget() async {
    final int requestEpoch = ++_loadEpoch;
    _isLoading = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      await _pendingWrite;
      final int targetYear = _selectedMonth.year;
      final int targetMonth = _selectedMonth.month;

      final Future<List<TransactionRecord>> txFuture = _transactionRepository
          .getTransactions();
      final Future<List<CategoryItem>?> catFuture = _categoryRepository == null
          ? Future<List<CategoryItem>?>.value(null)
          : _categoryRepository.getCategories();
      final Future<List<Account>?> accFuture = _accountRepository == null
          ? Future<List<Account>?>.value(null)
          : _accountRepository.getAccounts();
      final Future<MonthlyBudgetPlanSnapshot?> planFuture =
          _budgetRepository == null
          ? Future<MonthlyBudgetPlanSnapshot?>.value(null)
          : _budgetRepository.getMonthlyBudgetPlan(
              year: targetYear,
              month: targetMonth,
            );

      final List<TransactionRecord> loadedTx = await txFuture;
      final List<CategoryItem>? loadedCats = await catFuture;
      final List<Account>? loadedAccounts = await accFuture;
      final MonthlyBudgetPlanSnapshot? loadedPlan = await planFuture;

      if (_isDisposed || requestEpoch != _loadEpoch) {
        return;
      }

      _allTransactions = List<TransactionRecord>.unmodifiable(loadedTx);
      if (loadedCats != null) {
        _categories = List<CategoryItem>.unmodifiable(loadedCats);
        await _subscribeToCategories();
      }
      if (loadedAccounts != null && loadedAccounts.isNotEmpty) {
        final Account primary = loadedAccounts.firstWhere(
          (Account a) => a.isPrimary,
          orElse: () => loadedAccounts.first,
        );
        _currency = primary.currency;
      }
      if (_budgetRepository != null) {
        _applyPersistedPlan(loadedPlan);
      }

      _isLoading = false;
      _notifyIfActive();
    } catch (_) {
      if (_isDisposed || requestEpoch != _loadEpoch) {
        return;
      }
      _errorMessage = 'Failed to load monthly budget data.';
      _isLoading = false;
      _notifyIfActive();
    }
  }

  /// Navigates to the previous calendar month.
  void selectPreviousMonth() {
    selectMonth(DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1));
  }

  /// Navigates to the next calendar month.
  void selectNextMonth() {
    selectMonth(DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1));
  }

  /// Selects the calendar month containing [month] and loads its persisted
  /// budget plan when [BudgetRepository] is configured.
  void selectMonth(DateTime month) {
    final DateTime normalized = _normalizeMonth(month);
    if (normalized.year == _selectedMonth.year &&
        normalized.month == _selectedMonth.month) {
      return;
    }
    _selectedMonth = normalized;
    if (_budgetRepository != null) {
      // Immediately clear previous month's in-memory allocations before async
      // load completes so another month's numbers never bleed into this month.
      _applyPersistedPlan(null);
      _notifyIfActive();
      unawaited(_loadPersistedPlanForCurrentMonth());
      return;
    }
    _notifyIfActive();
  }

  /// Selects [month] and awaits restoration of its persisted budget plan.
  Future<void> selectMonthAndLoad(DateTime month) async {
    final DateTime normalized = _normalizeMonth(month);
    if (normalized.year != _selectedMonth.year ||
        normalized.month != _selectedMonth.month) {
      _selectedMonth = normalized;
      if (_budgetRepository != null) {
        _applyPersistedPlan(null);
        _notifyIfActive();
      }
    }
    if (_budgetRepository != null) {
      await _loadPersistedPlanForCurrentMonth();
    } else {
      _notifyIfActive();
    }
  }

  /// Resets selection to the current calendar month.
  void selectCurrentMonth() {
    selectMonth(_clock());
  }

  Future<void> _loadPersistedPlanForCurrentMonth() async {
    final BudgetRepository? repo = _budgetRepository;
    if (repo == null) {
      return;
    }
    final int monthEpoch = ++_monthLoadEpoch;
    final int year = _selectedMonth.year;
    final int month = _selectedMonth.month;
    try {
      await _pendingWrite;
      final MonthlyBudgetPlanSnapshot? plan = await repo.getMonthlyBudgetPlan(
        year: year,
        month: month,
      );
      if (_isDisposed ||
          monthEpoch != _monthLoadEpoch ||
          _selectedMonth.year != year ||
          _selectedMonth.month != month) {
        return;
      }
      _applyPersistedPlan(plan);
      _persistenceErrorMessage = null;
      _notifyIfActive();
    } catch (_) {
      if (_isDisposed || monthEpoch != _monthLoadEpoch) {
        return;
      }
      _persistenceErrorMessage = 'Could not load saved budget for this month.';
      _notifyIfActive();
    }
  }

  void _applyPersistedPlan(MonthlyBudgetPlanSnapshot? plan) {
    _plannedMonthlyIncomeMinor = plan?.monthlyIncomeMinor;
    _categoryAllocationsMinor
      ..clear()
      ..addAll(plan?.categoryAllocationsMinor ?? const <String, int>{});
    _fixedBills
      ..clear()
      ..addAll(plan?.fixedBills ?? const <FixedBillBudgetItem>[]);
  }

  void _enqueuePersistence(Future<void> Function(BudgetRepository repo) task) {
    final BudgetRepository? repo = _budgetRepository;
    if (repo == null) {
      return;
    }
    _pendingWrite = _pendingWrite.then((_) async {
      try {
        await task(repo);
        if (!_isDisposed && _persistenceErrorMessage != null) {
          _persistenceErrorMessage = null;
          _notifyIfActive();
        }
      } catch (_) {
        if (!_isDisposed) {
          _persistenceErrorMessage =
              'Could not save budget changes. Please try again.';
          _notifyIfActive();
        }
      }
    });
  }

  int _assignedLimitForCategory(String categoryId) {
    final int raw = _categoryAllocationsMinor[categoryId] ?? 0;
    return raw < 0 ? 0 : raw;
  }

  Future<void> _subscribeToCategories() async {
    final CategoryRepository? repo = _categoryRepository;
    if (repo == null || _categoriesSubscription != null) {
      return;
    }
    _categoriesSubscription = repo.watchCategories().listen((
      List<CategoryItem> updated,
    ) {
      if (_isDisposed) {
        return;
      }
      _categories = List<CategoryItem>.unmodifiable(updated);
      _notifyIfActive();
    });
  }

  MonthlyBudgetSummary _buildSummary() {
    final List<CategoryItem> expenseCategories = _categories
        .where((CategoryItem c) => c.type == TransactionType.expense)
        .toList(growable: false);

    int totalIncomeMinor = 0;
    int totalUsedMinor = 0;
    final Map<String, int> usedByCategory = <String, int>{};
    final Map<String, int> countByCategory = <String, int>{};

    for (final TransactionRecord tx in _allTransactions) {
      if (tx.occurredAt.year != _selectedMonth.year ||
          tx.occurredAt.month != _selectedMonth.month) {
        continue;
      }
      final Currency txCurrency =
          Currency.tryFromToken(tx.currency) ?? _currency;
      if (txCurrency != _currency) {
        continue;
      }
      if (tx.transactionType == TransactionDirection.credit) {
        totalIncomeMinor += tx.amountMinor;
      } else {
        totalUsedMinor += tx.amountMinor;
        final String catId = tx.effectiveCategoryId;
        usedByCategory[catId] = (usedByCategory[catId] ?? 0) + tx.amountMinor;
        countByCategory[catId] = (countByCategory[catId] ?? 0) + 1;
      }
    }

    int variableAssignedMinor = 0;
    final List<CategoryBudgetProgress> progressList =
        <CategoryBudgetProgress>[];
    for (final CategoryItem category in expenseCategories) {
      final int assigned = _assignedLimitForCategory(category.id);
      variableAssignedMinor += assigned;
      progressList.add(
        CategoryBudgetProgress(
          category: category,
          assignedMinor: assigned,
          usedMinor: usedByCategory[category.id] ?? 0,
          transactionCount: countByCategory[category.id] ?? 0,
        ),
      );
    }

    final int fixedBillsTotalMinor = totalFixedBillsMinor;
    final int unifiedTotalAssignedMinor =
        variableAssignedMinor + fixedBillsTotalMinor;

    return MonthlyBudgetSummary(
      year: _selectedMonth.year,
      month: _selectedMonth.month,
      currency: _currency,
      totalIncomeMinor: _plannedMonthlyIncomeMinor ?? totalIncomeMinor,
      totalAssignedMinor: unifiedTotalAssignedMinor,
      variableAssignedMinor: variableAssignedMinor,
      fixedBillsMinor: fixedBillsTotalMinor,
      totalUsedMinor: totalUsedMinor,
      categories: List<CategoryBudgetProgress>.unmodifiable(progressList),
    );
  }

  static DateTime _normalizeMonth(DateTime date) =>
      DateTime(date.year, date.month, 1);

  void _notifyIfActive() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(_categoriesSubscription?.cancel());
    super.dispose();
  }
}
