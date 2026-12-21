import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/sms_account_mapping.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/sheet_drag_handle.dart';
import '../../../accounts/view_models/accounts_view_model.dart';
import '../../models/supported_sync_bank.dart';

/// Validated submission payload returned by [SmsAccountMappingSheet].
class SmsAccountMappingFormResult {
  /// Creates an [SmsAccountMappingFormResult].
  const SmsAccountMappingFormResult({
    required this.bankFormat,
    required this.targetAccountType,
    this.accountId,
    this.accountReference,
    required this.allowAutoSync,
  });

  /// Selected internal bank format identifier (e.g. `'bankOfCeylon'`).
  final String bankFormat;

  /// Selected target bank account type (`savings` or `current`).
  final SyncTargetAccountType targetAccountType;

  /// Optional preserved linked Dhare account ID when editing legacy mappings.
  final String? accountId;

  /// Optional masked account reference (blank means bank-wide default).
  final String? accountReference;

  /// Whether matching SMS messages may auto-record for this bank rule.
  final bool allowAutoSync;
}

/// Bottom sheet for adding or updating a monitored bank SMS rule.
class SmsAccountMappingSheet extends StatefulWidget {
  /// Creates an [SmsAccountMappingSheet].
  const SmsAccountMappingSheet({
    super.key,
    this.accounts = const [],
    this.accountsViewModel,
    this.initialMapping,
  });

  /// Optional existing accounts used only to infer legacy mapping account type.
  final List<Account> accounts;

  /// Optional accounts view model retained for constructor compatibility.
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
  final TextEditingController _referenceController = TextEditingController();

  late String _selectedBankId;
  SyncTargetAccountType? _selectedAccountType;
  bool _allowAutoSync = false;

  bool get _isEditing => widget.initialMapping != null;

  @override
  void initState() {
    super.initState();
    final SmsAccountMapping? initial = widget.initialMapping;
    final SupportedSyncBank? matchedBank = initial == null
        ? null
        : SupportedSyncBank.tryById(initial.bankFormat);
    _selectedBankId =
        matchedBank?.id ?? SupportedSyncBank.selectableBanks.first.id;
    _selectedAccountType = _resolveInitialAccountType(initial);
    _allowAutoSync = initial?.allowAutoSync ?? false;
    if (initial != null && initial.accountReferenceNormalized.isNotEmpty) {
      _referenceController.text = initial.accountReferenceNormalized;
    }
  }

  SyncTargetAccountType? _resolveInitialAccountType(
    SmsAccountMapping? initial,
  ) {
    if (initial == null) {
      return null;
    }
    final String? normalizedType = SmsAccountMapping.normalizeTargetAccountType(
      initial.targetAccountType,
    );
    if (normalizedType == 'savings') {
      return SyncTargetAccountType.savings;
    }
    if (normalizedType == 'current') {
      return SyncTargetAccountType.current;
    }
    final String? linkedAccountId = initial.accountId?.trim();
    if (linkedAccountId != null && linkedAccountId.isNotEmpty) {
      final List<Account> knownAccounts =
          widget.accountsViewModel?.accounts ?? widget.accounts;
      for (final Account account in knownAccounts) {
        if (account.id == linkedAccountId) {
          return SupportedSyncBank.classifyAccountType(account);
        }
      }
    }
    return null;
  }

  void _onBankChanged(String? nextBankId) {
    if (nextBankId == null || nextBankId == _selectedBankId) {
      return;
    }
    setState(() {
      _selectedBankId = nextBankId;
    });
  }

  void _onAccountTypeChanged(SyncTargetAccountType? nextType) {
    if (nextType == null || nextType == _selectedAccountType) {
      return;
    }
    setState(() {
      _selectedAccountType = nextType;
    });
    _targetTypeFieldKey.currentState?.didChange(nextType);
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
    final SyncTargetAccountType? targetType = _selectedAccountType;
    if (targetType == null) {
      return;
    }
    final SmsAccountMapping? initial = widget.initialMapping;
    final String? preservedAccountId =
        initial != null && initial.bankFormat == _selectedBankId
        ? initial.accountId
        : null;
    final String trimmedRef = _referenceController.text.trim();
    Navigator.of(context).pop(
      SmsAccountMappingFormResult(
        bankFormat: _selectedBankId,
        targetAccountType: targetType,
        accountId: preservedAccountId,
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
                  labelText: 'Bank Name',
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
              FormField<SyncTargetAccountType>(
                key: _targetTypeFieldKey,
                initialValue: _selectedAccountType,
                validator: (SyncTargetAccountType? value) {
                  if (value == null) {
                    return 'Please select a target account type.';
                  }
                  return null;
                },
                builder: (FormFieldState<SyncTargetAccountType> field) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Target Account Type',
                        style: textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: _AccountTypeTile(
                              label: 'Savings',
                              icon: Icons.savings_outlined,
                              selected:
                                  _selectedAccountType ==
                                  SyncTargetAccountType.savings,
                              onTap: () => _onAccountTypeChanged(
                                SyncTargetAccountType.savings,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: _AccountTypeTile(
                              label: 'Current',
                              icon: Icons.account_balance_outlined,
                              selected:
                                  _selectedAccountType ==
                                  SyncTargetAccountType.current,
                              onTap: () => _onAccountTypeChanged(
                                SyncTargetAccountType.current,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (field.hasError) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          field.errorText!,
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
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
                activeThumbColor: AppColors.onLime,
                activeTrackColor: AppColors.lime,
                value: _allowAutoSync,
                onChanged: (bool value) {
                  setState(() => _allowAutoSync = value);
                },
                title: Text(
                  'Allow Auto-Sync',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Automatically record SMS alerts matching this rule when Auto-Sync mode is enabled.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: _selectedAccountType == null ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.lime,
                  foregroundColor: AppColors.onLime,
                  minimumSize: const Size.fromHeight(AppSizes.tapTarget),
                  shape: AppShapes.squircle(14),
                ),
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountTypeTile extends StatelessWidget {
  const _AccountTypeTile({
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

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.lime : colorScheme.surfaceContainerHighest,
        shape: AppShapes.squircle(
          12,
          side: BorderSide(
            color: selected ? AppColors.lime : colorScheme.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.tapTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: selected
                        ? AppColors.onLime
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
                            ? AppColors.onLime
                            : colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
