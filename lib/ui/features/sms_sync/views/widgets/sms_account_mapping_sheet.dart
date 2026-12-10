import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/sms_account_mapping.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../accounts/view_models/accounts_view_model.dart';
import '../../../accounts/views/widgets/add_account_sheet.dart';
import '../../models/supported_sync_bank.dart';

/// Validated submission payload returned by [SmsAccountMappingSheet].
class SmsAccountMappingFormResult {
  /// Creates an [SmsAccountMappingFormResult].
  const SmsAccountMappingFormResult({
    required this.bankFormat,
    required this.accountId,
    this.accountReference,
    required this.allowAutoSync,
  });

  /// Selected internal bank format identifier (e.g. `'bankOfCeylon'`).
  final String bankFormat;

  /// Target Dhare account ID.
  final String accountId;

  /// Optional masked account reference (blank means bank-wide default).
  final String? accountReference;

  /// Whether matching SMS messages may auto-record to this account.
  final bool allowAutoSync;
}

/// Bottom sheet for adding or updating a bank-to-account SMS link rule.
class SmsAccountMappingSheet extends StatefulWidget {
  /// Creates an [SmsAccountMappingSheet].
  const SmsAccountMappingSheet({
    super.key,
    required this.accounts,
    this.accountsViewModel,
    this.initialMapping,
  });

  /// Existing Dhare accounts available for inspection and linking.
  final List<Account> accounts;

  /// Optional accounts view model used to create missing accounts in place.
  final AccountsViewModel? accountsViewModel;

  /// Optional existing mapping pre-filling the sheet for editing.
  final SmsAccountMapping? initialMapping;

  @override
  State<SmsAccountMappingSheet> createState() => _SmsAccountMappingSheetState();
}

class _SmsAccountMappingSheetState extends State<SmsAccountMappingSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final GlobalKey<FormFieldState<SyncTargetAccountType>> _targetTypeFieldKey =
      GlobalKey<FormFieldState<SyncTargetAccountType>>();
  final GlobalKey<FormFieldState<String>> _dhareAccountFieldKey =
      GlobalKey<FormFieldState<String>>();
  final TextEditingController _referenceController = TextEditingController();

  late String _selectedBankId;
  SyncTargetAccountType? _selectedAccountType;
  String? _selectedAccountId;
  bool _allowAutoSync = false;
  bool _isCreatingAccount = false;

  bool get _isEditing => widget.initialMapping != null;

  List<Account> get _suitableAccounts =>
      SupportedSyncBank.suitableTargetAccounts(
        widget.accountsViewModel?.accounts ?? widget.accounts,
      );

  @override
  void initState() {
    super.initState();
    final SmsAccountMapping? initial = widget.initialMapping;
    final SupportedSyncBank? matchedBank = initial == null
        ? null
        : SupportedSyncBank.tryById(initial.bankFormat);
    _selectedBankId =
        matchedBank?.id ?? SupportedSyncBank.selectableBanks.first.id;
    _initSelection(initial);
    _allowAutoSync = initial?.allowAutoSync ?? false;
    if (initial != null && initial.accountReferenceNormalized.isNotEmpty) {
      _referenceController.text = initial.accountReferenceNormalized;
    }
  }

  void _initSelection(SmsAccountMapping? initial) {
    final List<Account> suitable = _suitableAccounts;
    if (initial != null) {
      for (final Account acc in suitable) {
        if (acc.id == initial.accountId) {
          _selectedAccountId = acc.id;
          _selectedAccountType = SupportedSyncBank.classifyAccountType(acc);
          return;
        }
      }
      _selectedAccountId = null;
      _selectedAccountType = null;
      return;
    }
    _applySuggestedSelectionForBank(_selectedBankId, suitable);
  }

  /// Auto-selects only when a unique suitable account matches [bankFormatId]
  /// and classifies cleanly as Savings or Current.
  void _applySuggestedSelectionForBank(
    String bankFormatId,
    List<Account> suitable,
  ) {
    final List<Account> matches = SupportedSyncBank.matchingAccountsForBank(
      bankFormatId: bankFormatId,
      accounts: suitable,
    );
    if (matches.length == 1) {
      final SyncTargetAccountType? matchedType =
          SupportedSyncBank.classifyAccountType(matches.single);
      if (matchedType != null) {
        _selectedAccountType = matchedType;
        _selectedAccountId = matches.single.id;
        return;
      }
    }
    _selectedAccountType = null;
    _selectedAccountId = null;
  }

  /// Auto-selects only when a unique suitable account matches both
  /// [bankFormatId] and [targetType].
  String? _resolveSuggestedAccountIdForType(
    String bankFormatId,
    SyncTargetAccountType targetType,
    List<Account> suitable,
  ) {
    final List<Account> matches =
        SupportedSyncBank.matchingAccountsForBankAndType(
          bankFormatId: bankFormatId,
          targetType: targetType,
          accounts: suitable,
        );
    return matches.length == 1 ? matches.single.id : null;
  }

  void _onBankChanged(String? nextBankId) {
    if (nextBankId == null || nextBankId == _selectedBankId) {
      return;
    }
    final List<Account> suitable = _suitableAccounts;
    setState(() {
      _selectedBankId = nextBankId;
      _applySuggestedSelectionForBank(nextBankId, suitable);
    });
    _targetTypeFieldKey.currentState?.didChange(_selectedAccountType);
    _dhareAccountFieldKey.currentState?.didChange(_selectedAccountId);
  }

  void _onAccountTypeChanged(SyncTargetAccountType? nextType) {
    if (nextType == null || nextType == _selectedAccountType) {
      return;
    }
    final String? suggestedId = _resolveSuggestedAccountIdForType(
      _selectedBankId,
      nextType,
      _suitableAccounts,
    );
    setState(() {
      _selectedAccountType = nextType;
      _selectedAccountId = suggestedId;
    });
    _dhareAccountFieldKey.currentState?.didChange(suggestedId);
  }

  Future<void> _openCreateAccountFlow(SyncTargetAccountType accountType) async {
    final AccountsViewModel? accountsVm = widget.accountsViewModel;
    if (accountsVm == null || _isCreatingAccount) {
      return;
    }

    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final AddAccountResult? result =
        await showModalBottomSheet<AddAccountResult>(
          context: context,
          isScrollControlled: true,
          backgroundColor: colorScheme.surfaceContainerHigh,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (BuildContext context) =>
              AddAccountSheet(initialSubtitle: accountType.defaultSubtitle),
        );

    if (!mounted || result == null) {
      return;
    }

    setState(() => _isCreatingAccount = true);
    try {
      await accountsVm.addAccount(
        name: result.name,
        subtitle: result.subtitle,
        balanceMinor: result.balanceMinor,
        currency: result.currency,
        type: result.type,
        color: result.color,
        isPrimary: result.isPrimary,
      );
      if (!mounted) {
        return;
      }
      final String? suggestedId = _resolveSuggestedAccountIdForType(
        _selectedBankId,
        accountType,
        _suitableAccounts,
      );
      setState(() {
        _selectedAccountId = suggestedId;
      });
      _dhareAccountFieldKey.currentState?.didChange(suggestedId);
    } finally {
      if (mounted) {
        setState(() => _isCreatingAccount = false);
      }
    }
  }

  Account? _findAccountById(String accountId, List<Account> accounts) {
    for (final Account acc in accounts) {
      if (acc.id == accountId) {
        return acc;
      }
    }
    return null;
  }

  @override
  void dispose() {
    _referenceController.dispose();
    super.dispose();
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final String? accountId = _selectedAccountId;
    if (accountId == null || accountId.isEmpty) {
      return;
    }
    if (_findAccountById(accountId, _suitableAccounts) == null) {
      return;
    }
    final String trimmedRef = _referenceController.text.trim();
    Navigator.of(context).pop(
      SmsAccountMappingFormResult(
        bankFormat: _selectedBankId,
        accountId: accountId,
        accountReference: trimmedRef.isEmpty ? null : trimmedRef,
        allowAutoSync: _allowAutoSync,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final double bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final String sheetTitle = _isEditing
        ? 'Edit Bank Account'
        : 'Add Bank Account';

    final List<Account> suitable = _suitableAccounts;
    final SyncTargetAccountType? selectedType = _selectedAccountType;
    final List<Account> typedAccounts = selectedType == null
        ? const []
        : SupportedSyncBank.orderedTargetAccounts(
            bankFormatId: _selectedBankId,
            accounts: SupportedSyncBank.accountsForTargetType(
              targetType: selectedType,
              accounts: suitable,
            ),
          );
    final List<Account> matchingTypedAccounts = selectedType == null
        ? const []
        : SupportedSyncBank.matchingAccountsForBankAndType(
            bankFormatId: _selectedBankId,
            targetType: selectedType,
            accounts: suitable,
          );
    final Account? legacyEditedAccount =
        _isEditing && selectedType == null && _selectedAccountId != null
        ? _findAccountById(_selectedAccountId!, suitable)
        : null;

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
              Text(
                sheetTitle,
                style: textTheme.titleLarge?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _selectedBankId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Bank',
                  border: OutlineInputBorder(),
                ),
                items: SupportedSyncBank.selectableBanks
                    .map(
                      (SupportedSyncBank bank) => DropdownMenuItem<String>(
                        value: bank.id,
                        child: Text(bank.displayName),
                      ),
                    )
                    .toList(growable: false),
                onChanged: _onBankChanged,
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<SyncTargetAccountType>(
                key: _targetTypeFieldKey,
                initialValue: _selectedAccountType,
                isExpanded: true,
                hint: const Text('Select target account'),
                decoration: const InputDecoration(
                  labelText: 'Target Account',
                  border: OutlineInputBorder(),
                ),
                items: SyncTargetAccountType.values
                    .map(
                      (SyncTargetAccountType type) =>
                          DropdownMenuItem<SyncTargetAccountType>(
                            value: type,
                            child: Text(
                              type.label,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                    )
                    .toList(growable: false),
                validator: (SyncTargetAccountType? value) {
                  if (value == null && _selectedAccountId == null) {
                    return 'Please select a target bank account.';
                  }
                  return null;
                },
                onChanged: _onAccountTypeChanged,
              ),
              if (selectedType != null) ...[
                const SizedBox(height: AppSpacing.md),
                if (typedAccounts.isEmpty)
                  _MissingAccountTypePrompt(
                    accountType: selectedType,
                    noSuitableBankAccounts: suitable.isEmpty,
                    canCreateAccount: widget.accountsViewModel != null,
                    isCreating: _isCreatingAccount,
                    onCreateAccount: () => _openCreateAccountFlow(selectedType),
                  )
                else ...[
                  DropdownButtonFormField<String>(
                    key: _dhareAccountFieldKey,
                    initialValue: _selectedAccountId,
                    isExpanded: true,
                    hint: Text('Select ${selectedType.label}'),
                    decoration: const InputDecoration(
                      labelText: 'Account',
                      border: OutlineInputBorder(),
                    ),
                    items: typedAccounts
                        .map(
                          (Account acc) => DropdownMenuItem<String>(
                            value: acc.id,
                            child: Text(
                              SupportedSyncBank.formatAccountLabel(acc),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(growable: false),
                    validator: (String? value) {
                      if (value == null || value.isEmpty) {
                        return 'Please select a target bank account.';
                      }
                      return null;
                    },
                    onChanged: (String? value) {
                      setState(() => _selectedAccountId = value);
                    },
                  ),
                  if (matchingTypedAccounts.isEmpty &&
                      widget.accountsViewModel != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _isCreatingAccount
                            ? null
                            : () => _openCreateAccountFlow(selectedType),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text('Create ${selectedType.label}'),
                      ),
                    ),
                  ],
                ],
              ] else if (suitable.isEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Select Savings Account or Current Account to create and link a bank account (Cash on Hand cannot be used as a bank target).',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ] else if (legacyEditedAccount != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Linked account: ${SupportedSyncBank.formatAccountLabel(legacyEditedAccount)}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _referenceController,
                decoration: const InputDecoration(
                  labelText: 'Account / Card Reference (optional)',
                  hintText: 'e.g. XXXXXXXXXX906 or ****4102',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _allowAutoSync,
                onChanged: (bool value) {
                  setState(() => _allowAutoSync = value);
                },
                title: const Text('Allow Auto-Sync'),
                subtitle: const Text(
                  'Automatically record SMS alerts matching this rule when Auto-Sync mode is enabled.',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: _selectedAccountId == null || _isCreatingAccount
                    ? null
                    : _save,
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MissingAccountTypePrompt extends StatelessWidget {
  const _MissingAccountTypePrompt({
    required this.accountType,
    required this.noSuitableBankAccounts,
    required this.canCreateAccount,
    required this.isCreating,
    required this.onCreateAccount,
  });

  final SyncTargetAccountType accountType;
  final bool noSuitableBankAccounts;
  final bool canCreateAccount;
  final bool isCreating;
  final VoidCallback onCreateAccount;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String message = noSuitableBankAccounts
        ? 'No ${accountType.label} found. Create one before linking (Cash on Hand cannot be used as a bank target).'
        : 'No ${accountType.label} found. Create a ${accountType.label} before linking.';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (canCreateAccount) ...[
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: isCreating ? null : onCreateAccount,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text('Create ${accountType.label}'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
