import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/currency.dart';
import '../../../../../domain/models/dashboard_transaction.dart';
import '../../../../../domain/models/expense_input.dart';
import '../../../../core/theme/app_theme.dart';

class AddExpenseSheet extends StatefulWidget {
  const AddExpenseSheet({
    super.key,
    required this.accounts,
    required this.onConfirm,
  });

  final List<Account> accounts;
  final Future<void> Function(NewExpenseData data) onConfirm;

  static Future<void> show(
      BuildContext context, {
        required List<Account> accounts,
        required Future<void> Function(NewExpenseData data) onConfirm,
      }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.darkBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext context) {
        return AddExpenseSheet(
          accounts: accounts,
          onConfirm: onConfirm,
        );
      },
    );
  }

  @override
  State<AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<AddExpenseSheet> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _merchantController = TextEditingController();

  TransactionCategory _selectedCategory = TransactionCategory.dining;
  late String _selectedAccountId;
  bool _isSaving = false;
  bool _isExpenseSelected = true;
  String? _errorText;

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
    final Account? primary = widget.accounts.cast<Account?>().firstWhere(
          (Account? a) => a?.isPrimary ?? false,
      orElse: () => widget.accounts.isNotEmpty ? widget.accounts.first : null,
    );
    _selectedAccountId = primary?.id ?? '';
  }

  @override
  void dispose() {
    _amountController.dispose();
    _merchantController.dispose();
    super.dispose();
  }

  Future<void> _handleConfirm() async {
    final String rawAmount = _amountController.text.replaceAll(',', '').trim();
    final double? amount = double.tryParse(rawAmount);

    if (amount == null || amount <= 0) {
      setState(() => _errorText = 'Please enter an amount greater than 0.');
      return;
    }

    final Account? account = _selectedAccount;
    if (account == null) {
      setState(() => _errorText = 'Please select an account to pay from.');
      return;
    }

    final String merchant = _merchantController.text.trim().isEmpty
        ? _selectedCategory.label
        : _merchantController.text.trim();

    setState(() {
      _errorText = null;
      _isSaving = true;
    });

    try {
      await widget.onConfirm(
        NewExpenseData(
          amount: amount,
          merchant: merchant,
          category: _selectedCategory,
          accountId: account.id,
          currency: account.currency,
          createdAt: DateTime.now(),
        ),
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets viewInsets = MediaQuery.viewInsetsOf(context);
    final Account? account = _selectedAccount;
    final String currencyCode =
    (account?.currency ?? Currency.lkr).name.toUpperCase();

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
                  color: AppColors.darkCardSurface,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    child: const SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.close_rounded,
                        color: AppColors.darkOnSurface,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    'Add Transaction',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.darkOnSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 40),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            // Expense / Income Toggle Pill
            Center(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.darkCardSurface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AppColors.lime.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () => setState(() => _isExpenseSelected = true),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _isExpenseSelected
                              ? AppColors.lime
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Expense',
                          style: TextStyle(
                            color: _isExpenseSelected
                                ? AppColors.onLime
                                : AppColors.darkOnSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _isExpenseSelected = false),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: !_isExpenseSelected
                              ? AppColors.lime
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Income',
                          style: TextStyle(
                            color: !_isExpenseSelected
                                ? AppColors.onLime
                                : AppColors.darkOnSurfaceVariant,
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
                color: AppColors.lime.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: AppColors.lime.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    'Enter Amount Spent',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.darkOnSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '$currencyCode ',
                        style:
                        Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: AppColors.lime,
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
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .displaySmall
                              ?.copyWith(
                            color: AppColors.lime,
                            fontWeight: FontWeight.w800,
                          ),
                          decoration: InputDecoration(
                            hintText: '0.00',
                            hintStyle: Theme.of(context)
                                .textTheme
                                .displaySmall
                                ?.copyWith(
                              color: AppColors.lime.withValues(alpha: 0.35),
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
                    'Tap amount to enter with keypad',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.darkOnSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.darkCardSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.darkCardBorder),
              ),
              child: TextField(
                controller: _merchantController,
                style: const TextStyle(color: AppColors.darkOnSurface),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  icon: Icon(
                    Icons.storefront_rounded,
                    color: AppColors.lime,
                    size: 20,
                  ),
                  hintText: 'Merchant or note (e.g., Pizza Hut Colombo)',
                  hintStyle: TextStyle(
                    color: AppColors.darkOnSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Select Category',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.darkOnSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Required',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.lime,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: TransactionCategory.values.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.15,
              ),
              itemBuilder: (BuildContext context, int index) {
                final TransactionCategory category =
                TransactionCategory.values[index];
                final bool selected = category == _selectedCategory;
                return _ExpenseCategoryTile(
                  category: category,
                  isSelected: selected,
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
                style: const TextStyle(
                  color: AppColors.darkError,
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
                  backgroundColor: AppColors.lime,
                  foregroundColor: AppColors.onLime,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.onLime,
                  ),
                )
                    : const Text(
                  'Confirm & Add Transaction',
                  style: TextStyle(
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

  Widget _buildAccountSelector(Account selectedAccount) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.darkCardSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.darkCardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: selectedAccount.color.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.account_balance_rounded,
              color: selectedAccount.color,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selectedAccount.id,
                isExpanded: true,
                dropdownColor: AppColors.darkSurfaceElevated,
                icon: const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.darkOnSurfaceVariant,
                ),
                items: widget.accounts.map((Account acc) {
                  final String code = acc.currency.name.toUpperCase();
                  return DropdownMenuItem<String>(
                    value: acc.id,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Pay from ${acc.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.darkOnSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          'Current Balance: $code ${acc.balance.toStringAsFixed(2)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.darkOnSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (String? newId) {
                  if (newId != null) {
                    setState(() => _selectedAccountId = newId);
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseCategoryTile extends StatelessWidget {
  const _ExpenseCategoryTile({
    required this.category,
    required this.isSelected,
    required this.onTap,
  });

  final TransactionCategory category;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.lime.withValues(alpha: 0.12)
              : AppColors.darkCardSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.lime : AppColors.darkCardBorder,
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
                  const Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.lime,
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
                  style: const TextStyle(
                    color: AppColors.darkOnSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  isSelected ? 'Selected' : 'Expense',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isSelected
                        ? AppColors.lime
                        : AppColors.darkOnSurfaceVariant,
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