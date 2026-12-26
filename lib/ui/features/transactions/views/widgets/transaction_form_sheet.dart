import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/currency.dart';
import '../../../../../domain/models/dashboard_transaction.dart';
import '../../../../../domain/models/transaction_record.dart';
import '../../../../core/formatters/thousands_separator_input_formatter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../sms_sync/views/widgets/sms_parsing_provenance_badge.dart';

/// Validated submission payload returned by [TransactionFormSheet].
class TransactionFormResult {
  /// Creates a [TransactionFormResult].
  const TransactionFormResult({
    required this.account,
    required this.transactionType,
    required this.amountMinor,
    required this.category,
    required this.description,
    required this.occurredAt,
    this.originalTransaction,
  });

  /// Selected target account (determines currency and bank association).
  final Account account;

  /// Debit or credit transaction direction.
  final TransactionDirection transactionType;

  /// Positive amount in integer minor units.
  final int amountMinor;

  /// Selected spending/income category.
  final TransactionCategory category;

  /// Trimmed merchant or transaction description.
  final String description;

  /// Selected occurrence timestamp.
  final DateTime occurredAt;

  /// Original transaction when editing an existing entry, or `null` when adding.
  final TransactionRecord? originalTransaction;

  /// Builds an updated [TransactionRecord] preserving [originalTransaction]
  /// provenance and SMS metadata when editing.
  ///
  /// For SMS-imported transactions, preserves immutable bank identity,
  /// direction, account assignment, currency, and category.
  TransactionRecord? toUpdatedRecord({DateTime? updatedAt}) {
    final TransactionRecord? original = originalTransaction;
    if (original == null) {
      return null;
    }
    if (original.isSmsImported) {
      return original.copyWith(
        amountMinor: amountMinor,
        description: description,
        occurredAt: occurredAt,
        updatedAt: updatedAt ?? DateTime.now(),
      );
    }
    final bool accountChanged = original.accountId != account.id;
    return original.copyWith(
      accountId: account.id,
      transactionType: transactionType,
      amountMinor: amountMinor,
      currency: account.currency.code,
      bankName: accountChanged ? account.name : original.bankName,
      description: description,
      category: category,
      occurredAt: occurredAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }
}

/// Modal bottom sheet form for creating or editing a ledger transaction using
/// exact integer minor-unit currency validation.
class TransactionFormSheet extends StatefulWidget {
  /// Creates a [TransactionFormSheet].
  const TransactionFormSheet({
    super.key,
    required this.accounts,
    this.initialTransaction,
    this.initialOccurredAt,
  });

  /// Available accounts from which currency and bank name are derived.
  final List<Account> accounts;

  /// Existing transaction to edit; when `null`, creates a new manual entry.
  final TransactionRecord? initialTransaction;

  /// Optional initial timestamp override used for deterministic tests when
  /// [initialTransaction] is `null`.
  final DateTime? initialOccurredAt;

  @override
  State<TransactionFormSheet> createState() => _TransactionFormSheetState();
}

class _TransactionFormSheetState extends State<TransactionFormSheet> {
  static final DateFormat _dateFormat = DateFormat('dd MMM yyyy');
  static final DateFormat _timeFormat = DateFormat('hh:mm a');

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  late TransactionDirection _direction;
  late TransactionCategory _category;
  late DateTime _occurredAt;
  String? _selectedAccountId;

  bool get _isEditing => widget.initialTransaction != null;

  bool get _isSmsImported => widget.initialTransaction?.isSmsImported ?? false;

  Account? get _selectedAccount {
    final String? id = _selectedAccountId;
    if (id == null) {
      return null;
    }
    for (final Account account in widget.accounts) {
      if (account.id == id) {
        return account;
      }
    }
    // Never silently substitute an unrelated account for SMS-imported entries.
    if (_isSmsImported) {
      return null;
    }
    return widget.accounts.isNotEmpty ? widget.accounts.first : null;
  }

  @override
  void initState() {
    super.initState();
    final TransactionRecord? initial = widget.initialTransaction;
    final Account? initialAccount = _resolveInitialAccount(initial);
    _selectedAccountId = initialAccount?.id;
    _direction = initial?.transactionType ?? TransactionDirection.debit;
    _category = initial?.category ?? TransactionCategory.groceries;
    _occurredAt =
        initial?.occurredAt ?? widget.initialOccurredAt ?? DateTime.now();

    if (initial != null && initialAccount != null) {
      final Currency formatCurrency =
          Currency.tryFromCode(initial.currency) ?? initialAccount.currency;
      _amountController.text = _formatEditableMinorAmount(
        initial.amountMinor,
        formatCurrency,
      );
      _descriptionController.text = initial.description;
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Account? _resolveInitialAccount(TransactionRecord? initial) {
    if (widget.accounts.isEmpty) {
      return null;
    }
    if (initial != null) {
      for (final Account account in widget.accounts) {
        if (account.id == initial.accountId) {
          if (initial.isSmsImported && account.isPhysicalCashWallet) {
            return null;
          }
          return account;
        }
      }
      // For SMS-imported transactions, never silently fall back to primary/first
      // or an unrelated bank account if the assigned account is missing.
      if (initial.isSmsImported) {
        return null;
      }
    }
    for (final Account account in widget.accounts) {
      if (account.isPrimary) {
        return account;
      }
    }
    return widget.accounts.first;
  }

  String _formatEditableMinorAmount(int amountMinor, Currency currency) {
    final int factor = currency.minorUnitsFactor;
    final int major = amountMinor ~/ factor;
    final int fraction = amountMinor % factor;
    if (currency.decimalDigits == 0) {
      return major.toString();
    }
    final String padded = fraction.toString().padLeft(
      currency.decimalDigits,
      '0',
    );
    return '$major.$padded';
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (!mounted || picked == null) {
      return;
    }
    setState(() {
      _occurredAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _occurredAt.hour,
        _occurredAt.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_occurredAt),
    );
    if (!mounted || picked == null) {
      return;
    }
    setState(() {
      _occurredAt = DateTime(
        _occurredAt.year,
        _occurredAt.month,
        _occurredAt.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  void _submit() {
    final Account? account = _selectedAccount;
    if (account == null) {
      return;
    }
    if (_isSmsImported &&
        (account.isPhysicalCashWallet ||
            account.id != widget.initialTransaction!.accountId)) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final int? amountMinor = account.currency.tryParseMinorUnits(
      _amountController.text,
    );
    if (amountMinor == null || amountMinor <= 0) {
      return;
    }
    Navigator.of(context).pop(
      TransactionFormResult(
        account: account,
        transactionType: _isSmsImported
            ? widget.initialTransaction!.transactionType
            : _direction,
        amountMinor: amountMinor,
        category: _isSmsImported
            ? widget.initialTransaction!.category
            : _category,
        description: _descriptionController.text.trim(),
        occurredAt: _occurredAt,
        originalTransaction: widget.initialTransaction,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final double bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final Account? account = _selectedAccount;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        bottomInset + AppSpacing.lg,
      ),
      child: account == null
          ? _NoAccountsState(isEditing: _isEditing)
          : SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _SheetDragHandle(),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      _isEditing ? 'Edit Transaction' : 'Add Transaction',
                      style: textTheme.titleLarge?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (widget.initialTransaction != null &&
                        (widget.initialTransaction!.source !=
                                TransactionSource.manual ||
                            widget.initialTransaction!.parsingSource !=
                                null)) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: SmsParsingProvenanceBadge(
                          parsingSource:
                              widget.initialTransaction!.parsingSource,
                          templateId: widget.initialTransaction!.templateId,
                          templateVersion:
                              widget.initialTransaction!.templateVersion,
                          isPendingReview: false,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    if (_isSmsImported) ...[
                      _SmsReadOnlyMetaCard(
                        bankName: widget.initialTransaction!.bankName,
                        direction: widget.initialTransaction!.transactionType,
                        currencyCode: account.currency.code,
                        accountLabel:
                            '${account.name} (${account.currency.code})',
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                            child: _DirectionOption(
                              label: 'Debit',
                              icon: Icons.arrow_upward_rounded,
                              selected:
                                  _direction == TransactionDirection.debit,
                              onTap: () => setState(
                                () => _direction = TransactionDirection.debit,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: _DirectionOption(
                              label: 'Credit',
                              icon: Icons.arrow_downward_rounded,
                              selected:
                                  _direction == TransactionDirection.credit,
                              onTap: () => setState(
                                () => _direction = TransactionDirection.credit,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      DropdownButtonFormField<String>(
                        initialValue: account.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Account',
                          border: OutlineInputBorder(),
                        ),
                        items: widget.accounts
                            .map(
                              (Account item) => DropdownMenuItem<String>(
                                value: item.id,
                                child: Text(
                                  '${item.name} (${item.currency.code})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: (String? nextId) {
                          if (nextId != null) {
                            setState(() => _selectedAccountId = nextId);
                          }
                        },
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      _DerivedAccountMeta(
                        currencyCode: account.currency.code,
                        bankName:
                            _isEditing &&
                                widget.initialTransaction!.accountId ==
                                    account.id
                            ? widget.initialTransaction!.bankName
                            : account.name,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _amountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        ThousandsSeparatorInputFormatter(
                          maxDecimalDigits: account.currency.decimalDigits,
                          allowNegative: false,
                          allowInvalidPassthrough: true,
                        ),
                      ],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Amount',
                        hintText: '0.00',
                        prefixText: '${account.currency.code} ',
                        border: const OutlineInputBorder(),
                      ),
                      validator: (String? value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Enter an amount';
                        }
                        final int? parsedMinor = account.currency
                            .tryParseMinorUnits(value);
                        if (parsedMinor == null) {
                          return 'Enter a valid amount (max ${account.currency.decimalDigits} decimals)';
                        }
                        if (parsedMinor <= 0) {
                          return 'Amount must be greater than zero';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _descriptionController,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                        hintText: 'e.g. Keells Super groceries',
                        border: OutlineInputBorder(),
                      ),
                      validator: (String? value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Enter a description';
                        }
                        return null;
                      },
                    ),
                    if (!_isSmsImported) ...[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Category',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: TransactionCategory.values
                            .map(
                              (TransactionCategory category) => _CategoryOption(
                                category: category,
                                selected: _category == category,
                                onTap: () =>
                                    setState(() => _category = category),
                              ),
                            )
                            .toList(growable: false),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: _PickerTile(
                            label: 'Date',
                            value: _dateFormat.format(_occurredAt),
                            icon: Icons.calendar_today_outlined,
                            onTap: _pickDate,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _PickerTile(
                            label: 'Time',
                            value: _timeFormat.format(_occurredAt),
                            icon: Icons.schedule_rounded,
                            onTap: _pickTime,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    FilledButton(
                      onPressed: _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: colorScheme.primary,
                        foregroundColor: colorScheme.onPrimary,
                        minimumSize: const Size.fromHeight(AppSizes.tapTarget),
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(14)),
                        ),
                      ),
                      child: Text(
                        _isEditing ? 'Update Transaction' : 'Save Transaction',
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _SmsReadOnlyMetaCard extends StatelessWidget {
  const _SmsReadOnlyMetaCard({
    required this.bankName,
    required this.direction,
    required this.currencyCode,
    required this.accountLabel,
  });

  final String bankName;
  final TransactionDirection direction;
  final String currencyCode;
  final String accountLabel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    Widget row(String label, String value, {Color? highlightColor}) {
      return Row(
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: highlightColor ?? colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      );
    }

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        shape: AppShapes.squircle(
          14,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row('Bank', bankName, highlightColor: AppColors.lime),
            const SizedBox(height: 6),
            row(
              'Type',
              direction == TransactionDirection.credit ? 'Credit' : 'Debit',
              highlightColor: direction == TransactionDirection.credit
                  ? AppColors.skyBlue
                  : colorScheme.onSurface,
            ),
            const SizedBox(height: 6),
            row('Currency', currencyCode),
            const SizedBox(height: 6),
            row('Account', accountLabel),
          ],
        ),
      ),
    );
  }
}

class _SheetDragHandle extends StatelessWidget {
  const _SheetDragHandle();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.outlineVariant,
          borderRadius: const BorderRadius.all(Radius.circular(999)),
        ),
        child: const SizedBox(width: 40, height: 4),
      ),
    );
  }
}

class _NoAccountsState extends StatelessWidget {
  const _NoAccountsState({required this.isEditing});

  final bool isEditing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SheetDragHandle(),
        const SizedBox(height: AppSpacing.md),
        Text(
          isEditing ? 'Edit Transaction' : 'Add Transaction',
          style: textTheme.titleLarge?.copyWith(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Icon(
          Icons.account_balance_wallet_outlined,
          size: 36,
          color: colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'No accounts available',
          textAlign: TextAlign.center,
          style: textTheme.titleMedium?.copyWith(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Add a bank account or cash wallet before recording a transaction.',
          textAlign: TextAlign.center,
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSizes.tapTarget),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(14)),
            ),
          ),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _DerivedAccountMeta extends StatelessWidget {
  const _DerivedAccountMeta({
    required this.currencyCode,
    required this.bankName,
  });

  final String currencyCode;
  final String bankName;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Text(
      'Currency: $currencyCode · Bank: $bankName',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: textTheme.labelSmall?.copyWith(
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _DirectionOption extends StatelessWidget {
  const _DirectionOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? colorScheme.primary
              : colorScheme.surfaceContainerHighest,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          border: Border.all(
            color: selected ? colorScheme.primary : colorScheme.outlineVariant,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected
                    ? colorScheme.onPrimary
                    : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelLarge?.copyWith(
                    color: selected
                        ? colorScheme.onPrimary
                        : colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryOption extends StatelessWidget {
  const _CategoryOption({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final TransactionCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? colorScheme.primary
              : colorScheme.surfaceContainerHighest,
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          border: Border.all(
            color: selected ? colorScheme.primary : colorScheme.outlineVariant,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                category.icon,
                size: 16,
                color: selected
                    ? colorScheme.onPrimary
                    : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                category.label,
                style: textTheme.labelMedium?.copyWith(
                  color: selected
                      ? colorScheme.onPrimary
                      : colorScheme.onSurface,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 18, color: colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
