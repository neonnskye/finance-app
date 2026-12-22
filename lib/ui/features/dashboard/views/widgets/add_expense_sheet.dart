import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/category.dart';
import '../../../../../domain/models/currency.dart';
import '../../../../../domain/models/expense_input.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class AddExpenseSheet extends StatefulWidget {
  const AddExpenseSheet({
    super.key,
    required this.accounts,
    required this.categories,
    required this.onConfirm,
    this.initialAccountId,
  });

  final List<Account> accounts;
  final List<CategoryItem> categories;
  final Future<void> Function(NewExpenseData data) onConfirm;
  final String? initialAccountId;

  static Future<void> show(
    BuildContext context, {
    required List<Account> accounts,
    required List<CategoryItem> categories,
    required Future<void> Function(NewExpenseData data) onConfirm,
    String? initialAccountId,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: AppShapes.topSquircle(24),
      builder: (BuildContext context) {
        return AddExpenseSheet(
          accounts: accounts,
          categories: categories,
          onConfirm: onConfirm,
          initialAccountId: initialAccountId,
        );
      },
    );
  }

  @override
  State<AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<AddExpenseSheet> {
  static const Color _incomeAccent = Color(0xFF38BDF8);
  static const Color _onIncomeAccent = Color(0xFF041E2E);

  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _merchantController = TextEditingController();

  CategoryItem? _selectedCategory;
  late String _selectedAccountId;
  Currency? _selectedCurrency;
  bool _isSaving = false;
  bool _isExpenseSelected = true;
  String? _errorText;

  Color _activeAccent(ColorScheme colorScheme) =>
      _isExpenseSelected ? colorScheme.primary : _incomeAccent;

  Color _onActiveAccent(ColorScheme colorScheme) =>
      _isExpenseSelected ? colorScheme.onPrimary : _onIncomeAccent;

  List<CategoryItem> get _visibleCategories {
    final TransactionType targetType = _isExpenseSelected
        ? TransactionType.expense
        : TransactionType.income;
    return widget.categories
        .where((CategoryItem c) => c.type == targetType)
        .toList(growable: false);
  }

  CategoryItem? _defaultCategoryForMode({required bool isExpense}) {
    final TransactionType targetType = isExpense
        ? TransactionType.expense
        : TransactionType.income;
    final List<CategoryItem> matching = widget.categories
        .where((CategoryItem c) => c.type == targetType)
        .toList(growable: false);
    if (matching.isEmpty) return null;
    final String preferredId = isExpense ? 'dining' : 'salary';
    for (final CategoryItem category in matching) {
      if (category.id == preferredId) return category;
    }
    return matching.first;
  }

  Account? get _selectedAccount {
    if (widget.accounts.isEmpty) return null;
    for (final Account account in widget.accounts) {
      if (account.id == _selectedAccountId) return account;
    }
    return widget.accounts.first;
  }

  @override
  void initState() {
    super.initState();
    _selectedCategory = _defaultCategoryForMode(isExpense: _isExpenseSelected);
    Account? initial;
    if (widget.initialAccountId != null) {
      for (final Account account in widget.accounts) {
        if (account.id == widget.initialAccountId) {
          initial = account;
          break;
        }
      }
    }
    initial ??= widget.accounts.cast<Account?>().firstWhere(
      (Account? a) => a?.isPrimary ?? false,
      orElse: () => widget.accounts.isNotEmpty ? widget.accounts.first : null,
    );
    _selectedAccountId = initial?.id ?? '';
    _selectedCurrency = _selectedAccount?.currency;
  }

  @override
  void didUpdateWidget(covariant AddExpenseSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    final Currency? accountCurrency = _selectedAccount?.currency;
    if (_selectedCurrency != accountCurrency) {
      _selectedCurrency = accountCurrency;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    super.dispose();
  }

  void _setTransactionMode({required bool isExpense}) {
    if (_isExpenseSelected == isExpense) return;
    setState(() {
      _isExpenseSelected = isExpense;
      _selectedCategory = _defaultCategoryForMode(isExpense: isExpense);
      _errorText = null;
    });
  }

  Future<void> _handleConfirm() async {
    final int? amountCents = MoneyFormatter.parseMinorUnits(
      _amountController.text,
    );

    if (amountCents == null || amountCents <= 0) {
      setState(() => _errorText = 'Please enter an amount greater than 0.');
      return;
    }

    final Account? account = _selectedAccount;
    if (account == null) {
      setState(() => _errorText = 'Please select an account.');
      return;
    }

    final String merchant = _merchantController.text.trim();
    if (merchant.isEmpty) {
      setState(
        () => _errorText = _isExpenseSelected
            ? 'Please enter a merchant name.'
            : 'Please enter an income source.',
      );
      return;
    }

    final CategoryItem? category = _selectedCategory;
    if (category == null) {
      setState(() => _errorText = 'Please select a category.');
      return;
    }

    final Currency transactionCurrency = _selectedCurrency ?? account.currency;
    if (transactionCurrency != account.currency) {
      setState(
        () => _errorText =
            'Transaction currency must match ${account.name} (${account.currency.code}).',
      );
      return;
    }

    setState(() {
      _errorText = null;
      _isSaving = true;
    });

    try {
      await widget.onConfirm(
        NewExpenseData(
          amountCents: amountCents,
          merchant: merchant,
          category: category,
          accountId: account.id,
          currency: account.currency,
          createdAt: DateTime.now(),
          type: _isExpenseSelected
              ? TransactionType.expense
              : TransactionType.income,
        ),
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on CurrencyMismatchException catch (e) {
      if (mounted) {
        setState(() => _errorText = e.message);
      }
    } on StateError catch (e) {
      if (mounted) {
        setState(() => _errorText = e.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final EdgeInsets viewInsets = MediaQuery.viewInsetsOf(context);
    final Account? account = _selectedAccount;
    final Currency effectiveCurrency =
        _selectedCurrency ?? account?.currency ?? Currency.lkr;
    final String currencyCode = effectiveCurrency.code;
    final Color accent = _activeAccent(colorScheme);
    final Color onAccent = _onActiveAccent(colorScheme);
    final List<CategoryItem> categories = _visibleCategories;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Material(
                  color: colorScheme.surfaceContainerHigh,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.close_rounded,
                        color: colorScheme.onSurface,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    _isExpenseSelected ? 'Add Transaction' : 'Record Inflow',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 40),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Center(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: accent.withValues(alpha: 0.6)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () => _setTransactionMode(isExpense: true),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _isExpenseSelected
                              ? colorScheme.primary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Expense',
                          style: TextStyle(
                            color: _isExpenseSelected
                                ? colorScheme.onPrimary
                                : colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _setTransactionMode(isExpense: false),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: !_isExpenseSelected
                              ? _incomeAccent
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Income',
                          style: TextStyle(
                            color: !_isExpenseSelected
                                ? _onIncomeAccent
                                : colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.lg,
              ),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: accent.withValues(alpha: 0.35)),
              ),
              child: Column(
                children: [
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      Text(
                        _isExpenseSelected
                            ? 'Enter Amount Spent'
                            : 'Enter Income Received',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                      if (account != null)
                        _LockedCurrencyBadge(
                          currency: effectiveCurrency,
                          accentColor: accent,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        _isExpenseSelected
                            ? '$currencyCode '
                            : '+$currencyCode ',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      IntrinsicWidth(
                        child: TextField(
                          controller: _amountController,
                          autofocus: true,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [_CommaNumberInputFormatter()],
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.displaySmall
                              ?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w800,
                              ),
                          decoration: InputDecoration(
                            hintText: '0.00',
                            hintStyle: Theme.of(context).textTheme.displaySmall
                                ?.copyWith(
                                  color: accent.withValues(alpha: 0.35),
                                  fontWeight: FontWeight.w800,
                                ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _isExpenseSelected
                        ? 'Tap amount to enter with keypad'
                        : 'Tap to edit amount with keypad',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: TextField(
                controller: _merchantController,
                style: TextStyle(color: colorScheme.onSurface),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  icon: Icon(
                    _isExpenseSelected
                        ? Icons.storefront_rounded
                        : Icons.work_outline_rounded,
                    color: accent,
                    size: 20,
                  ),
                  hintText: _isExpenseSelected
                      ? 'Merchant'
                      : 'Monthly Base Salary ',
                  hintStyle: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              _isExpenseSelected ? 'Select Category' : 'Income Category',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: categories.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.15,
              ),
              itemBuilder: (BuildContext context, int index) {
                final CategoryItem category = categories[index];
                final bool selected = category == _selectedCategory;
                return _TransactionCategoryTile(
                  category: category,
                  isSelected: selected,
                  accentColor: accent,
                  onTap: () => setState(() => _selectedCategory = category),
                );
              },
            ),
            const SizedBox(height: 12),
            if (widget.accounts.isNotEmpty) _buildAccountSelector(account!),
            if (_errorText != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _errorText!,
                style: TextStyle(
                  color: colorScheme.error,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: _isSaving ? null : _handleConfirm,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: onAccent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isSaving
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: onAccent,
                        ),
                      )
                    : Text(
                        _isExpenseSelected
                            ? 'Confirm & Add Transaction'
                            : 'Confirm & Record Income',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAccountPicker(Account selectedAccount) async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final Account? picked = await showModalBottomSheet<Account>(
      context: context,
      backgroundColor: colorScheme.surface,
      shape: AppShapes.topSquircle(24),
      builder: (BuildContext sheetContext) {
        return _AccountPickerSheet(
          title: _isExpenseSelected ? 'Pay From' : 'Deposit Into',
          accounts: widget.accounts,
          selectedAccountId: selectedAccount.id,
          accentColor: _activeAccent(colorScheme),
        );
      },
    );
    if (!mounted || picked == null) {
      return;
    }
    setState(() {
      _selectedAccountId = picked.id;
      _selectedCurrency = picked.currency;
      _errorText = null;
    });
  }

  Widget _buildAccountSelector(Account selectedAccount) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;
    final String prefix = _isExpenseSelected ? 'Pay from' : 'Deposit into';
    final bool isCash = selectedAccount.type == AccountType.cash;
    final String balanceText = MoneyFormatter.formatWithCodeMinor(
      selectedAccount.balanceMinor,
      selectedAccount.currency,
    );

    return Material(
      color: colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(
        16,
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openAccountPicker(selectedAccount),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: selectedAccount.color,
                  shape: AppShapes.squircle(10),
                ),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(
                    isCash
                        ? Icons.account_balance_wallet_outlined
                        : Icons.account_balance_rounded,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$prefix ${selectedAccount.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colorScheme.onSurface,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Balance: $balanceText',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountPickerSheet extends StatelessWidget {
  const _AccountPickerSheet({
    required this.title,
    required this.accounts,
    required this.selectedAccountId,
    required this.accentColor,
  });

  final String title;
  final List<Account> accounts;
  final String selectedAccountId;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          12,
          AppSpacing.md,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
                  borderRadius: const BorderRadius.all(Radius.circular(2)),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                child: Material(
                  color: colorScheme.surfaceContainerHigh,
                  shape: AppShapes.squircle(
                    20,
                    side: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : colorScheme.outlineVariant,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int i = 0; i < accounts.length; i++) ...[
                        _AccountPickerRow(
                          account: accounts[i],
                          isSelected: accounts[i].id == selectedAccountId,
                          accentColor: accentColor,
                          onTap: () => Navigator.of(context).pop(accounts[i]),
                        ),
                        if (i < accounts.length - 1)
                          Divider(
                            height: 1,
                            indent: 68,
                            endIndent: AppSpacing.md,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.06)
                                : colorScheme.outlineVariant,
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountPickerRow extends StatelessWidget {
  const _AccountPickerRow({
    required this.account,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  final Account account;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isCash = account.type == AccountType.cash;
    final String balanceText = MoneyFormatter.formatWithCodeMinor(
      account.balanceMinor,
      account.currency,
    );

    return Material(
      color: isSelected
          ? accentColor.withValues(alpha: 0.10)
          : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 14,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: account.color,
                  shape: AppShapes.squircle(11),
                ),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    isCash
                        ? Icons.account_balance_wallet_outlined
                        : Icons.account_balance_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      account.subtitle?.isNotEmpty == true
                          ? account.subtitle!
                          : (isCash ? 'Cash Wallet' : 'Bank Account'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                balanceText,
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_circle_rounded, color: accentColor, size: 18),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LockedCurrencyBadge extends StatelessWidget {
  const _LockedCurrencyBadge({
    required this.currency,
    required this.accentColor,
  });

  final Currency currency;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.14),
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        border: Border.all(color: accentColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline_rounded, size: 12, color: accentColor),
          const SizedBox(width: 4),
          Text(
            '${currency.code} (${currency.symbol})',
            style: TextStyle(
              color: accentColor,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _CommaNumberInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final String raw = newValue.text.replaceAll(',', '');
    if (raw.isEmpty) {
      return const TextEditingValue();
    }

    // Allow only digits and up to one decimal point with at most 2 decimal digits.
    if (!RegExp(r'^\d*\.?\d{0,2}$').hasMatch(raw)) {
      return oldValue;
    }

    final List<String> parts = raw.split('.');
    String integerPart = parts[0];
    final String? decimalPart = parts.length > 1 ? parts[1] : null;

    // Strip leading zeros unless the value is just "0" or "0.xx".
    if (integerPart.length > 1) {
      integerPart = integerPart.replaceFirst(RegExp(r'^0+'), '');
      if (integerPart.isEmpty) integerPart = '0';
    }

    final String formattedInt = _addCommas(integerPart);
    final String formatted = decimalPart != null
        ? '$formattedInt.$decimalPart'
        : formattedInt;

    // Preserve logical cursor offset (counting non-comma characters before cursor).
    final int cursorIndex = newValue.selection.end.clamp(
      0,
      newValue.text.length,
    );
    final int nonCommaCharsBeforeCursor = newValue.text
        .substring(0, cursorIndex)
        .replaceAll(',', '')
        .length;

    int newCursorOffset = 0;
    int counted = 0;
    while (newCursorOffset < formatted.length &&
        counted < nonCommaCharsBeforeCursor) {
      if (formatted[newCursorOffset] != ',') {
        counted++;
      }
      newCursorOffset++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursorOffset),
    );
  }

  static String _addCommas(String digits) {
    if (digits.length <= 3) return digits;
    final StringBuffer buffer = StringBuffer();
    final int remainder = digits.length % 3;
    if (remainder > 0) {
      buffer.write(digits.substring(0, remainder));
    }
    for (int i = remainder; i < digits.length; i += 3) {
      if (buffer.isNotEmpty) buffer.write(',');
      buffer.write(digits.substring(i, i + 3));
    }
    return buffer.toString();
  }
}

class _TransactionCategoryTile extends StatelessWidget {
  const _TransactionCategoryTile({
    required this.category,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  final CategoryItem category;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withValues(alpha: 0.14)
              : colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? accentColor : colorScheme.outlineVariant,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: category.badgeBackground,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    category.icon,
                    color: category.iconColor,
                    size: 16,
                  ),
                ),
                if (isSelected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: accentColor,
                    size: 16,
                  ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  category.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  isSelected ? 'Selected' : category.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isSelected
                        ? accentColor
                        : colorScheme.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
