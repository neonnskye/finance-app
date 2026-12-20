import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/currency.dart';
import '../../../../../domain/models/dashboard_transaction.dart';
import '../../../../../domain/models/pending_sms_transaction.dart';
import '../../../../../domain/models/transaction_record.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';
import 'sms_parsing_provenance_badge.dart';

/// Action returned by [PendingSmsEditSheet].
enum PendingSmsEditAction { confirm, dismiss }

/// Result returned when closing [PendingSmsEditSheet].
class PendingSmsEditResult {
  /// Creates a confirmation result with user-edited fields.
  const PendingSmsEditResult.confirm({
    required Account this.account,
    required TransactionDirection this.transactionType,
    required int this.amountMinor,
    required TransactionCategory this.category,
    required String this.description,
    required DateTime this.occurredAt,
  }) : action = PendingSmsEditAction.confirm;

  /// Creates a dismissal result.
  const PendingSmsEditResult.dismiss()
    : action = PendingSmsEditAction.dismiss,
      account = null,
      transactionType = null,
      amountMinor = null,
      category = null,
      description = null,
      occurredAt = null;

  /// Selected user action.
  final PendingSmsEditAction action;

  /// Target Dhare account when confirming.
  final Account? account;

  /// Debit or credit direction when confirming.
  final TransactionDirection? transactionType;

  /// Validated integer minor-unit amount when confirming.
  final int? amountMinor;

  /// Selected category when confirming.
  final TransactionCategory? category;

  /// Trimmed merchant or description when confirming.
  final String? description;

  /// Selected occurrence timestamp when confirming.
  final DateTime? occurredAt;
}

/// Modal bottom sheet allowing review and editing of a [PendingSmsTransaction]
/// before confirming or dismissing it.
class PendingSmsEditSheet extends StatefulWidget {
  /// Creates a [PendingSmsEditSheet].
  const PendingSmsEditSheet({
    super.key,
    required this.pending,
    required this.accounts,
    this.initialCategory = TransactionCategory.bills,
  });

  /// Pending SMS transaction under review.
  final PendingSmsTransaction pending;

  /// Available Dhare accounts.
  final List<Account> accounts;

  /// Initial category selection.
  final TransactionCategory initialCategory;

  @override
  State<PendingSmsEditSheet> createState() => _PendingSmsEditSheetState();
}

class _PendingSmsEditSheetState extends State<PendingSmsEditSheet> {
  static final DateFormat _dateFormat = DateFormat('dd MMM yyyy');
  static final DateFormat _timeFormat = DateFormat('hh:mm a');

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;

  late TransactionDirection _direction;
  late TransactionCategory _category;
  late DateTime _occurredAt;
  String? _selectedAccountId;

  List<Account> get _eligibleAccounts => widget.accounts
      .where((Account account) => !account.isPhysicalCashWallet)
      .toList(growable: false);

  Currency? get _pendingCurrency =>
      Currency.tryFromToken(widget.pending.currency);

  Account? get _selectedAccount {
    final String? id = _selectedAccountId;
    if (id == null) {
      return null;
    }
    for (final Account account in _eligibleAccounts) {
      if (account.id == id) {
        return account;
      }
    }
    return null;
  }

  bool get _hasCompatibleCurrency {
    final Currency? pendingCurrency = _pendingCurrency;
    final Account? account = _selectedAccount;
    return pendingCurrency != null &&
        account != null &&
        !account.isPhysicalCashWallet &&
        account.currency == pendingCurrency;
  }

  @override
  void initState() {
    super.initState();
    _direction = widget.pending.transactionType == 'credit'
        ? TransactionDirection.credit
        : TransactionDirection.debit;
    _category = widget.initialCategory;
    _occurredAt = widget.pending.occurredAt;
    _selectedAccountId = _resolveInitialAccount()?.id;

    final Currency amountCurrency =
        _pendingCurrency ?? _selectedAccount?.currency ?? Currency.lkr;
    _amountController = TextEditingController(
      text: _formatEditableMinorAmount(
        widget.pending.amountMinor,
        amountCurrency,
      ),
    );
    _descriptionController = TextEditingController(
      text: widget.pending.description,
    );
  }

  Account? _resolveInitialAccount() {
    final List<Account> eligible = _eligibleAccounts;
    if (eligible.isEmpty) {
      return null;
    }
    final String? matchedId = widget.pending.matchedAccountId;
    if (matchedId != null) {
      for (final Account account in eligible) {
        if (account.id == matchedId) {
          return account;
        }
      }
      // Previous selection is unavailable or points to a physical cash wallet:
      // never silently substitute another account.
      return null;
    }
    final Currency? pendingCurrency = _pendingCurrency;
    if (pendingCurrency != null) {
      for (final Account account in eligible) {
        if (account.currency == pendingCurrency) {
          return account;
        }
      }
    }
    return null;
  }

  static String _formatEditableMinorAmount(int amountMinor, Currency currency) {
    final int factor = currency.minorUnitsFactor;
    final int whole = amountMinor.abs() ~/ factor;
    final int remainder = amountMinor.abs() % factor;
    if (remainder == 0) {
      return whole.toString();
    }
    final String frac = remainder.toString().padLeft(
      currency.decimalDigits,
      '0',
    );
    return '$whole.$frac';
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _occurredAt,
      firstDate: DateTime(2020),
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

  void _confirm() {
    final Account? account = _selectedAccount;
    final Currency? pendingCurrency = _pendingCurrency;
    if (account == null ||
        account.isPhysicalCashWallet ||
        pendingCurrency == null ||
        account.currency != pendingCurrency) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final int? amountMinor = pendingCurrency.tryParseMinorUnits(
      _amountController.text,
    );
    if (amountMinor == null || amountMinor <= 0) {
      return;
    }
    Navigator.of(context).pop(
      PendingSmsEditResult.confirm(
        account: account,
        transactionType: _direction,
        amountMinor: amountMinor,
        category: _category,
        description: _descriptionController.text.trim(),
        occurredAt: _occurredAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final double bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final Account? selectedAccount = _selectedAccount;
    final Currency? pendingCurrency = _pendingCurrency;

    final String? mismatchReason = _buildCurrencyMismatchMessage(
      pendingCurrency: pendingCurrency,
      selectedAccount: selectedAccount,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        bottomInset + AppSpacing.lg,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SheetHandle(),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Review Pending SMS',
                style: textTheme.titleLarge?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${widget.pending.bankName} · Sender: ${widget.pending.sender}'
                '${widget.pending.accountReference != null ? ' · A/C ${widget.pending.accountReference}' : ''}',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (widget.pending.availableBalanceMinor != null &&
                  pendingCurrency != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Informational SMS balance: '
                  '${MoneyFormatter.formatWithCodeMinor(widget.pending.availableBalanceMinor!, pendingCurrency, alwaysShowDecimals: true)}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (widget.pending.isPossibleDuplicate) ...[
                const SizedBox(height: AppSpacing.md),
                _AlertBanner(
                  icon: Icons.warning_amber_rounded,
                  title: 'Possible Duplicate Transaction',
                  message:
                      'A similar transaction already exists within 5 minutes. '
                      'Review carefully before confirming or dismiss.',
                  borderColor: const Color(0xFFF59E0B),
                  backgroundColor: const Color(0xFF2B2210),
                  foregroundColor: const Color(0xFFFBBF24),
                ),
              ],
              if (mismatchReason != null) ...[
                const SizedBox(height: AppSpacing.md),
                _AlertBanner(
                  icon: Icons.currency_exchange_rounded,
                  title: 'Currency Mismatch — Confirmation Blocked',
                  message: mismatchReason,
                  borderColor: colorScheme.error,
                  backgroundColor: colorScheme.error.withValues(alpha: 0.14),
                  foregroundColor: colorScheme.error,
                ),
              ],
              if (widget.pending.rawSms != null &&
                  widget.pending.rawSms!.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(AppSpacing.sm),
                    ),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Original SMS Message',
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.pending.rawSms!,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: _DirectionButton(
                      label: 'Debit',
                      icon: Icons.arrow_upward_rounded,
                      selected: _direction == TransactionDirection.debit,
                      onTap: () => setState(
                        () => _direction = TransactionDirection.debit,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _DirectionButton(
                      label: 'Credit',
                      icon: Icons.arrow_downward_rounded,
                      selected: _direction == TransactionDirection.credit,
                      onTap: () => setState(
                        () => _direction = TransactionDirection.credit,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (_eligibleAccounts.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: selectedAccount?.id,
                  isExpanded: true,
                  hint: Text(
                    'Select a ${pendingCurrency?.code ?? widget.pending.currency} bank account',
                  ),
                  decoration: InputDecoration(
                    labelText: 'Account (${widget.pending.currency} required)',
                    border: const OutlineInputBorder(),
                  ),
                  items: _eligibleAccounts
                      .map(
                        (Account acc) => DropdownMenuItem<String>(
                          value: acc.id,
                          child: Text(
                            '${acc.name} (${acc.currency.code})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(growable: false),
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Select an eligible bank account.';
                    }
                    return null;
                  },
                  onChanged: (String? value) {
                    if (value == null) {
                      return;
                    }
                    setState(() {
                      _selectedAccountId = value;
                    });
                  },
                )
              else
                _AlertBanner(
                  icon: Icons.account_balance_outlined,
                  title: 'No Eligible Bank Accounts',
                  message:
                      'Cash on Hand wallets cannot receive bank SMS transactions. '
                      'Add a ${widget.pending.currency} bank account before confirming.',
                  borderColor: colorScheme.error,
                  backgroundColor: colorScheme.error.withValues(alpha: 0.14),
                  foregroundColor: colorScheme.error,
                ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount',
                  prefixText:
                      '${pendingCurrency?.code ?? widget.pending.currency} ',
                  border: const OutlineInputBorder(),
                ),
                validator: (String? value) {
                  final Currency? parseCurrency =
                      pendingCurrency ?? selectedAccount?.currency;
                  if (parseCurrency == null) {
                    return 'Unsupported SMS currency.';
                  }
                  final int? parsed = parseCurrency.tryParseMinorUnits(
                    value ?? '',
                  );
                  if (parsed == null || parsed <= 0) {
                    return 'Enter a valid amount greater than 0.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _descriptionController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                ),
                validator: (String? value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a description.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Category',
                style: textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: TransactionCategory.values
                    .map(
                      (TransactionCategory cat) => ChoiceChip(
                        label: Text(cat.label),
                        selected: _category == cat,
                        onSelected: (bool selected) {
                          if (selected) {
                            setState(() => _category = cat);
                          }
                        },
                      ),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: SmsParsingProvenanceBadge(
                  parsingSource: widget.pending.parsingSource,
                  templateId: widget.pending.templateId,
                  templateVersion: widget.pending.templateVersion,
                  isPendingReview: true,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text(_dateFormat.format(_occurredAt)),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickTime,
                      icon: const Icon(Icons.schedule_rounded, size: 16),
                      label: Text(_timeFormat.format(_occurredAt)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          Navigator.of(context)
                              .pop(const PendingSmsEditResult.dismiss()),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colorScheme.error,
                      ),
                      child: const Text('Dismiss'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _hasCompatibleCurrency ? _confirm : null,
                      child: const Text('Confirm Transaction'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _buildCurrencyMismatchMessage({
    required Currency? pendingCurrency,
    required Account? selectedAccount,
  }) {
    if (_eligibleAccounts.isEmpty) {
      return null;
    }
    if (pendingCurrency == null) {
      return 'SMS currency "${widget.pending.currency}" is not supported.';
    }
    if (selectedAccount == null) {
      return 'Select a ${pendingCurrency.code} bank account to confirm.';
    }
    if (selectedAccount.currency != pendingCurrency) {
      return 'SMS is in ${pendingCurrency.code}, but "${selectedAccount.name}" '
          'uses ${selectedAccount.currency.code}. Select a matching '
          '${pendingCurrency.code} account before confirming.';
    }
    return null;
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: colorScheme.outline,
          borderRadius: const BorderRadius.all(Radius.circular(2)),
        ),
      ),
    );
  }
}

class _AlertBanner extends StatelessWidget {
  const _AlertBanner({
    required this.icon,
    required this.title,
    required this.message,
    required this.borderColor,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final IconData icon;
  final String title;
  final String message;
  final Color borderColor;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.sm)),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foregroundColor, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: textTheme.labelLarge?.copyWith(
                    color: foregroundColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: textTheme.bodySmall?.copyWith(color: foregroundColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectionButton extends StatelessWidget {
  const _DirectionButton({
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
    return Material(
      color: selected
          ? colorScheme.primary.withValues(alpha: 0.16)
          : colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        side: BorderSide(
          color: selected ? colorScheme.primary : colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: textTheme.labelLarge?.copyWith(
                  color: selected ? colorScheme.primary : colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
