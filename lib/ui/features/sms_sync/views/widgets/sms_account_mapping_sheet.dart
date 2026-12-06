import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/sms_account_mapping.dart';
import '../../../../core/theme/app_theme.dart';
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
    this.initialMapping,
  });

  /// Existing Dhare accounts available for inspection and linking.
  final List<Account> accounts;

  /// Optional existing mapping pre-filling the sheet for editing.
  final SmsAccountMapping? initialMapping;

  @override
  State<SmsAccountMappingSheet> createState() => _SmsAccountMappingSheetState();
}

class _SmsAccountMappingSheetState extends State<SmsAccountMappingSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final GlobalKey<FormFieldState<String>> _targetAccountFieldKey =
      GlobalKey<FormFieldState<String>>();
  final TextEditingController _referenceController = TextEditingController();

  late final List<Account> _suitableAccounts;
  late String _selectedBankId;
  String? _selectedAccountId;
  bool _allowAutoSync = false;

  bool get _isEditing => widget.initialMapping != null;

  @override
  void initState() {
    super.initState();
    _suitableAccounts = SupportedSyncBank.suitableTargetAccounts(
      widget.accounts,
    );
    final SmsAccountMapping? initial = widget.initialMapping;
    final SupportedSyncBank? matchedBank = initial == null
        ? null
        : SupportedSyncBank.tryById(initial.bankFormat);
    _selectedBankId =
        matchedBank?.id ?? SupportedSyncBank.selectableBanks.first.id;
    _selectedAccountId = _resolveInitialAccountId(initial);
    _allowAutoSync = initial?.allowAutoSync ?? false;
    if (initial != null && initial.accountReferenceNormalized.isNotEmpty) {
      _referenceController.text = initial.accountReferenceNormalized;
    }
  }

  String? _resolveInitialAccountId(SmsAccountMapping? initial) {
    if (_suitableAccounts.isEmpty) {
      return null;
    }
    if (initial != null) {
      for (final Account acc in _suitableAccounts) {
        if (acc.id == initial.accountId) {
          return acc.id;
        }
      }
      return null;
    }
    return _resolveSuggestedAccountId(_selectedBankId);
  }

  /// Auto-selects only when a unique suitable account matches [bankFormatId].
  ///
  /// When 0 or >1 suitable accounts match (e.g., both Savings and Current),
  /// returns `null` so an unrelated or unintended account is never picked
  /// silently.
  String? _resolveSuggestedAccountId(String bankFormatId) {
    final List<Account> matches = SupportedSyncBank.matchingAccountsForBank(
      bankFormatId: bankFormatId,
      accounts: _suitableAccounts,
    );
    return matches.length == 1 ? matches.single.id : null;
  }

  void _onBankChanged(String? nextBankId) {
    if (nextBankId == null || nextBankId == _selectedBankId) {
      return;
    }
    final String? suggestedAccountId = _resolveSuggestedAccountId(nextBankId);
    setState(() {
      _selectedBankId = nextBankId;
      _selectedAccountId = suggestedAccountId;
    });
    _targetAccountFieldKey.currentState?.didChange(suggestedAccountId);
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

    final List<Account> orderedAccounts =
        SupportedSyncBank.orderedTargetAccounts(
          bankFormatId: _selectedBankId,
          accounts: _suitableAccounts,
        );
    final List<Account> matchingAccounts =
        SupportedSyncBank.matchingAccountsForBank(
          bankFormatId: _selectedBankId,
          accounts: _suitableAccounts,
        );
    final String? helperNote = _buildSelectionHint(matchingAccounts);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        bottomInset + AppSpacing.lg,
      ),
      child: _suitableAccounts.isEmpty
          ? Column(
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
                Text(
                  'No suitable bank accounts found. Create a bank account before linking SMS alerts (Cash on Hand cannot be used as a bank target).',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ],
            )
          : SingleChildScrollView(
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
                            (SupportedSyncBank bank) =>
                                DropdownMenuItem<String>(
                                  value: bank.id,
                                  child: Text(bank.displayName),
                                ),
                          )
                          .toList(growable: false),
                      onChanged: _onBankChanged,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      key: _targetAccountFieldKey,
                      initialValue: _selectedAccountId,
                      isExpanded: true,
                      hint: const Text('Select target account'),
                      decoration: InputDecoration(
                        labelText: 'Target Account',
                        helperText: helperNote,
                        helperMaxLines: 2,
                        border: const OutlineInputBorder(),
                      ),
                      items: orderedAccounts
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
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _referenceController,
                      decoration: const InputDecoration(
                        labelText: 'Account / Card Reference (optional)',
                        hintText: 'e.g. XXXXXXXXXX906 or ****4102',
                        helperText: 'Use distinct references when linking multiple Savings/Current accounts for the same bank.',
                        helperMaxLines: 2,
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
                      onPressed: _selectedAccountId == null ? null : _save,
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  String? _buildSelectionHint(List<Account> matchingAccounts) {
    if (matchingAccounts.isEmpty) {
      return 'No matching bank account auto-selected. Pick an account above or create one first.';
    }
    if (matchingAccounts.length > 1) {
      return '${matchingAccounts.length} matching accounts found. Select the Savings or Current account to link.';
    }
    return null;
  }
}
