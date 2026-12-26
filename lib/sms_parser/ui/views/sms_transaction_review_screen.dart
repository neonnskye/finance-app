import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/core/formatters/thousands_separator_input_formatter.dart';
import '../../../ui/core/theme/app_theme.dart';
import '../../domain/models/parsed_sms_transaction.dart';
import '../../domain/models/sms_bank_format.dart';
import '../../domain/services/sms_transaction_validator.dart';
import '../view_models/sms_transaction_review_view_model.dart';
import 'widgets/validation_feedback_card.dart';

/// Review and edit screen for a [ParsedSmsTransaction] before confirmation.
class SmsTransactionReviewScreen extends StatefulWidget {
  /// Creates an [SmsTransactionReviewScreen].
  ///
  /// Supply either [viewModel] or [transaction] (with optional [validator]).
  const SmsTransactionReviewScreen({
    super.key,
    this.viewModel,
    this.transaction,
    this.validator = const SmsTransactionValidator(),
    this.allowUnrecognizedBank = false,
  }) : assert(
         viewModel != null || transaction != null,
         'Either viewModel or transaction must be provided',
       );

  /// Optional externally managed review view model.
  final SmsTransactionReviewViewModel? viewModel;

  /// Initial parsed transaction used when [viewModel] is not supplied.
  final ParsedSmsTransaction? transaction;

  /// Validator used when creating an internal view model.
  final SmsTransactionValidator validator;

  /// Whether non-fictional bank, merchant, or sender names are allowed.
  final bool allowUnrecognizedBank;

  @override
  State<SmsTransactionReviewScreen> createState() =>
      _SmsTransactionReviewScreenState();
}

class _SmsTransactionReviewScreenState
    extends State<SmsTransactionReviewScreen> {
  static final DateFormat _dateFormatter = DateFormat('dd MMM yyyy, hh:mm a');
  static const List<String> _currencies = ['LKR', 'USD'];
  static final List<String> _recognizedBanks = SmsBankFormat.values
      .where((SmsBankFormat format) => format.isKnown)
      .map((SmsBankFormat format) => format.bankName)
      .toList(growable: false);

  late final SmsTransactionReviewViewModel _viewModel;
  late final bool _ownsViewModel;

  late final TextEditingController _amountController;
  late final TextEditingController _currencyController;
  late final TextEditingController _bankNameController;
  late final TextEditingController _accountRefController;
  late final TextEditingController _descriptionController;

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _viewModel =
        widget.viewModel ??
        SmsTransactionReviewViewModel(
          originalTransaction: widget.transaction!,
          validator: widget.validator,
          allowUnrecognizedBank: widget.allowUnrecognizedBank,
        );

    final ParsedSmsTransaction draft = _viewModel.draftTransaction;
    _amountController = TextEditingController(text: _viewModel.amountInput);
    _currencyController = TextEditingController(text: draft.currency);
    _bankNameController = TextEditingController(text: draft.bankName);
    _accountRefController = TextEditingController(
      text: draft.accountReference ?? '',
    );
    _descriptionController = TextEditingController(text: draft.description);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _currencyController.dispose();
    _bankNameController.dispose();
    _accountRefController.dispose();
    _descriptionController.dispose();
    if (_ownsViewModel) {
      _viewModel.dispose();
    }
    super.dispose();
  }

  void _syncControllersFromDraft() {
    final ParsedSmsTransaction draft = _viewModel.draftTransaction;
    _amountController.text = _viewModel.amountInput;
    _currencyController.text = draft.currency;
    _bankNameController.text = draft.bankName;
    _accountRefController.text = draft.accountReference ?? '';
    _descriptionController.text = draft.description;
  }

  Future<void> _pickDate() async {
    final DateTime? existing = _viewModel.draftTransaction.occurredAt;
    final DateTime initialDate = existing ?? DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (!mounted || picked == null) {
      return;
    }
    final DateTime updated = DateTime(
      picked.year,
      picked.month,
      picked.day,
      existing?.hour ?? 0,
      existing?.minute ?? 0,
    );
    _viewModel.updateOccurredAt(updated);
  }

  void _resetEdits() {
    _viewModel.resetEdits();
    _syncControllersFromDraft();
  }

  void _confirm() {
    if (_viewModel.isConfirmed) {
      return;
    }
    final ParsedSmsTransaction? confirmed = _viewModel.confirm();
    if (confirmed == null) {
      return;
    }
    Navigator.of(context).pop(confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: _viewModel,
      builder: (BuildContext context, Widget? child) {
        final ParsedSmsTransaction draft = _viewModel.draftTransaction;
        final DateTime? occurredAt = draft.occurredAt;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Review & Edit Transaction'),
            actions: [
              if (_viewModel.hasChanges)
                TextButton(onPressed: _resetEdits, child: const Text('Reset')),
            ],
          ),
          body: SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _RawSmsReferenceCard(rawSms: _viewModel.rawSms),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Transaction Type',
                          style: textTheme.labelLarge?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: _TypeSelectorTile(
                                label: 'Debit',
                                icon: Icons.arrow_upward_rounded,
                                selected:
                                    draft.transactionType ==
                                    SmsTransactionType.debit,
                                onTap: () => _viewModel.updateTransactionType(
                                  SmsTransactionType.debit,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _TypeSelectorTile(
                                label: 'Credit',
                                icon: Icons.arrow_downward_rounded,
                                selected:
                                    draft.transactionType ==
                                    SmsTransactionType.credit,
                                onTap: () => _viewModel.updateTransactionType(
                                  SmsTransactionType.credit,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _amountController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: const [
                                  ThousandsSeparatorInputFormatter(
                                    allowNegative: false,
                                    allowInvalidPassthrough: true,
                                  ),
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Amount',
                                  hintText: '0.00',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: _viewModel.updateAmountInput,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: TextField(
                                controller: _currencyController,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: const InputDecoration(
                                  labelText: 'Currency',
                                  hintText: 'LKR',
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: _viewModel.updateCurrency,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          children: _currencies
                              .map(
                                (String code) => ActionChip(
                                  label: Text(code),
                                  onPressed: () {
                                    _currencyController.text = code;
                                    _viewModel.updateCurrency(code);
                                  },
                                ),
                              )
                              .toList(growable: false),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextField(
                          controller: _bankNameController,
                          decoration: const InputDecoration(
                            labelText: 'Bank Name',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: _viewModel.updateBankName,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: _recognizedBanks
                              .map(
                                (String bank) => ActionChip(
                                  label: Text(bank),
                                  onPressed: () {
                                    _bankNameController.text = bank;
                                    _viewModel.updateBankName(bank);
                                  },
                                ),
                              )
                              .toList(growable: false),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextField(
                          controller: _accountRefController,
                          decoration: const InputDecoration(
                            labelText: 'Account / Card Reference (optional)',
                            hintText: 'e.g. ****4102',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: _viewModel.updateAccountReference,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextField(
                          controller: _descriptionController,
                          decoration: const InputDecoration(
                            labelText: 'Description / Merchant',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: _viewModel.updateDescription,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHigh,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(14),
                            ),
                            border: Border.all(
                              color: colorScheme.outlineVariant,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Transaction Date',
                                  style: textTheme.labelMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  occurredAt == null
                                      ? 'Not set (missing)'
                                      : _dateFormatter.format(occurredAt),
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: _pickDate,
                                      icon: const Icon(
                                        Icons.calendar_today_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Pick Date'),
                                    ),
                                    if (occurredAt != null)
                                      TextButton(
                                        onPressed: () =>
                                            _viewModel.updateOccurredAt(null),
                                        child: const Text('Clear Date'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        ValidationFeedbackCard(
                          validationResult: _viewModel.validationResult,
                          showActionButton: false,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _viewModel.revalidate,
                                icon: const Icon(
                                  Icons.fact_check_outlined,
                                  size: 18,
                                ),
                                label: const Text('Revalidate'),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: const Text('Cancel'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        FilledButton.icon(
                          onPressed: _viewModel.canConfirm ? _confirm : null,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(
                              AppSizes.tapTarget,
                            ),
                          ),
                          icon: const Icon(Icons.check_rounded, size: 20),
                          label: const Text('Confirm Transaction'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RawSmsReferenceCard extends StatelessWidget {
  const _RawSmsReferenceCard({required this.rawSms});

  final String rawSms;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Original Raw SMS',
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: const BorderRadius.all(Radius.circular(999)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    child: Text(
                      'Read-only',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            SelectableText(
              rawSms,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeSelectorTile extends StatelessWidget {
  const _TypeSelectorTile({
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
          ? colorScheme.secondaryContainer
          : colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        side: BorderSide(
          color: selected ? colorScheme.primary : colorScheme.outlineVariant,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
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
              const SizedBox(width: AppSpacing.sm),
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
