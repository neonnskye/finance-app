import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/currency.dart';
import '../../../../../domain/models/dashboard_transaction.dart';
import '../../../../../domain/models/pending_sms_transaction.dart';
import '../../../../../domain/models/sms_account_mapping.dart';
import '../../../../../domain/models/transaction_record.dart';
import '../../../../../sms_parser/domain/services/sms_account_matcher.dart';
import '../../../../../sms_parser/domain/services/smart_categorizer.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/sheet_drag_handle.dart';
import 'sms_parsing_provenance_badge.dart';

/// Action returned by [PendingSmsEditSheet].
enum PendingSmsEditAction { confirm, dismiss }

/// Result returned when closing [PendingSmsEditSheet].
class PendingSmsEditResult {
  /// Creates a confirmation result preserving immutable bank, direction, and
  /// internally assigned bank account (or monitored-bank destination) alongside
  /// the user's edited amount, description, date, and time.
  const PendingSmsEditResult.confirm({
    this.account,
    this.useMonitoredBankDestination = false,
    this.destinationLabel,
    required TransactionDirection this.transactionType,
    required int this.amountMinor,
    required String this.description,
    required DateTime this.occurredAt,
    TransactionCategory this.category = TransactionCategory.bills,
    this.categoryName,
  }) : assert(
         account != null || useMonitoredBankDestination,
         'Either account or useMonitoredBankDestination must be provided.',
       ),
       action = PendingSmsEditAction.confirm;

  /// Creates a dismissal result.
  const PendingSmsEditResult.dismiss()
    : action = PendingSmsEditAction.dismiss,
      account = null,
      useMonitoredBankDestination = false,
      destinationLabel = null,
      transactionType = null,
      amountMinor = null,
      category = null,
      categoryName = null,
      description = null,
      occurredAt = null;

  /// Selected user action.
  final PendingSmsEditAction action;

  /// Internally assigned Dhare bank account when confirming against an
  /// existing account, or `null` when [useMonitoredBankDestination] is `true`.
  final Account? account;

  /// Whether confirmation resolves its destination from the active
  /// monitored-bank configuration.
  final bool useMonitoredBankDestination;

  /// Human-readable label for the confirmed destination account.
  final String? destinationLabel;

  /// Immutable debit or credit direction derived from the bank notification.
  final TransactionDirection? transactionType;

  /// Validated integer minor-unit amount when confirming.
  final int? amountMinor;

  /// Default internal category persisted on the ledger record.
  final TransactionCategory? category;

  /// Selected canonical expense category name (e.g. `'Groceries'`).
  final String? categoryName;

  /// Trimmed merchant or description when confirming.
  final String? description;

  /// User-reviewed occurrence date and time when confirming.
  final DateTime? occurredAt;
}

/// Modal bottom sheet allowing review and focused editing of a
/// [PendingSmsTransaction] before confirming or dismissing it.
///
/// Only Amount, Description, Date, and Time are editable. Bank identity,
/// transaction type, currency, and internally assigned bank account remain
/// read-only and immutable (no account dropdown or category selector).
class PendingSmsEditSheet extends StatefulWidget {
  /// Creates a [PendingSmsEditSheet].
  const PendingSmsEditSheet({
    super.key,
    required this.pending,
    required this.accounts,
    this.mappings = const [],
  });

  /// Pending SMS transaction under review.
  final PendingSmsTransaction pending;

  /// Available Dhare accounts.
  final List<Account> accounts;

  /// Active monitored-bank mappings configured under SMS Sync → Monitored Banks.
  final List<SmsAccountMapping> mappings;

  @override
  State<PendingSmsEditSheet> createState() => _PendingSmsEditSheetState();
}

class _PendingSmsEditSheetState extends State<PendingSmsEditSheet> {
  static final DateFormat _dateFormat = DateFormat('dd MMM yyyy');
  static final DateFormat _timeFormat = DateFormat('hh:mm a');

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  late final TextEditingController _descriptionController;

  late final TransactionDirection _direction;
  late DateTime _occurredAt;
  late String _selectedCategoryName;

  List<Account> get _eligibleAccounts =>
      SmsAccountMatcher.filterEligibleAccountsForPending(
        bankFormatName: widget.pending.bankFormat,
        transactionCurrency: widget.pending.currency,
        accounts: widget.accounts,
      );

  Currency? get _pendingCurrency =>
      Currency.tryFromToken(widget.pending.currency);

  SmsReviewAccountResolution get _resolution =>
      SmsAccountMatcher.resolveReviewAccountDestination(
        pending: widget.pending,
        accounts: widget.accounts,
        mappings: widget.mappings,
      );

  Account? get _assignedAccount => _resolution.account;

  bool get _canConfirm => _resolution.canConfirm;

  @override
  void initState() {
    super.initState();
    _direction = widget.pending.transactionType == 'credit'
        ? TransactionDirection.credit
        : TransactionDirection.debit;
    _occurredAt = widget.pending.occurredAt;
    _selectedCategoryName =
        SmartCategorizer.normalizeCategoryName(widget.pending.categoryName) ??
        'Other';

    final Currency amountCurrency =
        _pendingCurrency ?? _assignedAccount?.currency ?? Currency.lkr;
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

  void _confirm() {
    final SmsReviewAccountResolution resolution = _resolution;
    final Currency? pendingCurrency = _pendingCurrency;
    if (!resolution.canConfirm || pendingCurrency == null) {
      return;
    }
    if (resolution.account != null &&
        !SmsAccountMatcher.isAccountEligibleForPending(
          pending: widget.pending,
          account: resolution.account!,
        )) {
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
        account: resolution.account,
        useMonitoredBankDestination: resolution.isMonitoredBankDestination,
        destinationLabel: resolution.displayLabel,
        transactionType: _direction,
        amountMinor: amountMinor,
        category: SmartCategorizer.legacyCategoryForName(_selectedCategoryName),
        categoryName: _direction == TransactionDirection.debit
            ? _selectedCategoryName
            : null,
        description: _descriptionController.text.trim(),
        occurredAt: _occurredAt,
      ),
    );
  }

  InputDecoration _squircleInputDecoration({
    required BuildContext context,
    required String labelText,
    String? prefixText,
  }) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    const BorderRadius radius = BorderRadius.all(Radius.circular(14));

    return InputDecoration(
      labelText: labelText,
      prefixText: prefixText,
      filled: true,
      fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      border: const OutlineInputBorder(borderRadius: radius),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.lime, width: 1.5),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.darkError),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.darkError, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final double bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final List<Account> eligibleAccounts = _eligibleAccounts;
    final SmsReviewAccountResolution resolution = _resolution;
    final Account? assignedAccount = resolution.account;
    final Currency? pendingCurrency = _pendingCurrency;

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
              const SheetDragHandle(),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Review Pending SMS',
                style: textTheme.titleLarge?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  shape: AppShapes.squircle(
                    14,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ReadOnlyMetaRow(
                        label: 'Bank',
                        value: widget.pending.bankName,
                        highlightColor: AppColors.lime,
                      ),
                      const SizedBox(height: 6),
                      _ReadOnlyMetaRow(
                        label: 'Type',
                        value: _direction == TransactionDirection.credit
                            ? 'Credit'
                            : 'Debit',
                        highlightColor:
                            _direction == TransactionDirection.credit
                            ? AppColors.skyBlue
                            : colorScheme.onSurface,
                      ),
                      const SizedBox(height: 6),
                      _ReadOnlyMetaRow(
                        label: 'Currency',
                        value: pendingCurrency?.code ?? widget.pending.currency,
                      ),
                      if (resolution.displayLabel != null) ...[
                        const SizedBox(height: 6),
                        _ReadOnlyMetaRow(
                          label: 'Account',
                          value: resolution.displayLabel!,
                        ),
                      ],
                      if (widget.pending.accountReference != null) ...[
                        const SizedBox(height: 6),
                        _ReadOnlyMetaRow(
                          label: 'Account Ref',
                          value: widget.pending.accountReference!,
                        ),
                      ],
                      if (widget.pending.availableBalanceMinor != null &&
                          pendingCurrency != null) ...[
                        const SizedBox(height: 6),
                        _ReadOnlyMetaRow(
                          label: 'SMS Balance',
                          value: MoneyFormatter.formatWithCodeMinor(
                            widget.pending.availableBalanceMinor!,
                            pendingCurrency,
                            alwaysShowDecimals: true,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (widget.pending.isPossibleDuplicate) ...[
                const SizedBox(height: AppSpacing.md),
                const _AlertBanner(
                  icon: Icons.warning_amber_rounded,
                  title: 'Possible Duplicate Transaction',
                  message:
                      'A similar transaction already exists within 5 minutes. '
                      'Review carefully before confirming or dismiss.',
                  borderColor: Color(0xFFF59E0B),
                  backgroundColor: Color(0xFF2B2210),
                  foregroundColor: Color(0xFFFBBF24),
                ),
              ],
              if (!resolution.canConfirm) ...[
                const SizedBox(height: AppSpacing.md),
                _AlertBanner(
                  icon: Icons.account_balance_outlined,
                  title: eligibleAccounts.isEmpty
                      ? 'No Matching ${widget.pending.bankName} Account'
                      : 'Assigned ${widget.pending.bankName} Account Required',
                  message:
                      resolution.warningMessage ??
                      (eligibleAccounts.isEmpty
                          ? 'No ${widget.pending.bankName} (${widget.pending.currency}) '
                                'account was found. Configure ${widget.pending.bankName} under '
                                'SMS Sync → Monitored Banks before confirming. '
                                'Cash on Hand and other bank accounts cannot be used.'
                          : 'Configure a monitored bank mapping for ${widget.pending.bankName} '
                                'so Dhare can assign the exact ${widget.pending.currency} account.'),
                  borderColor: AppColors.darkError,
                  backgroundColor: AppColors.darkError.withValues(alpha: 0.14),
                  foregroundColor: AppColors.darkError,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: textTheme.bodyLarge?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                decoration: _squircleInputDecoration(
                  context: context,
                  labelText: 'Amount',
                  prefixText:
                      '${pendingCurrency?.code ?? widget.pending.currency} ',
                ),
                validator: (String? value) {
                  final Currency? parseCurrency =
                      pendingCurrency ?? assignedAccount?.currency;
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
                decoration: _squircleInputDecoration(
                  context: context,
                  labelText: 'Description',
                ),
                validator: (String? value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a description.';
                  }
                  return null;
                },
              ),
              if (_direction == TransactionDirection.debit) ...[
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategoryName,
                  decoration: _squircleInputDecoration(
                    context: context,
                    labelText: 'Category',
                  ),
                  dropdownColor: colorScheme.surfaceContainerHigh,
                  items: [
                    for (final String category
                        in SmartCategorizer.expenseCategoryNames)
                      DropdownMenuItem<String>(
                        value: category,
                        child: Text(category),
                      ),
                  ],
                  onChanged: (String? value) {
                    if (value != null) {
                      setState(() {
                        _selectedCategoryName = value;
                      });
                    }
                  },
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: _SheetPickerTile(
                      label: 'Date',
                      value: _dateFormat.format(_occurredAt),
                      icon: Icons.calendar_today_rounded,
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _SheetPickerTile(
                      label: 'Time',
                      value: _timeFormat.format(_occurredAt),
                      icon: Icons.schedule_rounded,
                      onTap: _pickTime,
                    ),
                  ),
                ],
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
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: _canConfirm ? _confirm : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.lime,
                  foregroundColor: AppColors.onLime,
                  minimumSize: const Size.fromHeight(AppSizes.tapTarget),
                  shape: AppShapes.squircle(14),
                ),
                child: const Text('Confirm Transaction'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: () =>
                    Navigator.of(context)
                        .pop(const PendingSmsEditResult.dismiss()),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.darkError,
                  minimumSize: const Size.fromHeight(AppSizes.tapTarget),
                  shape: AppShapes.squircle(14),
                ),
                child: const Text('Dismiss'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetPickerTile extends StatelessWidget {
  const _SheetPickerTile({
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
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      shape: AppShapes.squircle(
        14,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 18, color: AppColors.lime),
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

class _ReadOnlyMetaRow extends StatelessWidget {
  const _ReadOnlyMetaRow({
    required this.label,
    required this.value,
    this.highlightColor,
  });

  final String label;
  final String value;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        SizedBox(
          width: 96,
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
            style: textTheme.bodySmall?.copyWith(
              color: highlightColor ?? colorScheme.onSurface,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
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
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: backgroundColor,
        shape: AppShapes.squircle(14, side: BorderSide(color: borderColor)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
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
                    style: textTheme.bodySmall?.copyWith(
                      color: foregroundColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
