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

  /// Existing Dhare accounts available for linking.
  final List<Account> accounts;

  /// Optional existing mapping pre-filling the sheet for editing.
  final SmsAccountMapping? initialMapping;

  @override
  State<SmsAccountMappingSheet> createState() => _SmsAccountMappingSheetState();
}

class _SmsAccountMappingSheetState extends State<SmsAccountMappingSheet> {
  final TextEditingController _referenceController = TextEditingController();
  late String _selectedBankId;
  String? _selectedAccountId;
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
    _selectedAccountId = _resolveInitialAccountId(initial);
    _allowAutoSync = initial?.allowAutoSync ?? false;
    if (initial != null && initial.accountReferenceNormalized.isNotEmpty) {
      _referenceController.text = initial.accountReferenceNormalized;
    }
  }

  String? _resolveInitialAccountId(SmsAccountMapping? initial) {
    if (widget.accounts.isEmpty) {
      return null;
    }
    if (initial != null) {
      for (final Account acc in widget.accounts) {
        if (acc.id == initial.accountId) {
          return acc.id;
        }
      }
    }
    return widget.accounts.first.id;
  }

  @override
  void dispose() {
    _referenceController.dispose();
    super.dispose();
  }

  void _save() {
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

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        bottomInset + AppSpacing.lg,
      ),
      child: widget.accounts.isEmpty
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
                  'Create at least one account before linking bank SMS alerts.',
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
                    onChanged: (String? value) {
                      if (value != null) {
                        setState(() => _selectedBankId = value);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedAccountId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Target Account',
                      border: OutlineInputBorder(),
                    ),
                    items: widget.accounts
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
                    onChanged: (String? value) {
                      if (value != null) {
                        setState(() => _selectedAccountId = value);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _referenceController,
                    decoration: const InputDecoration(
                      labelText: 'Account / Card Reference (optional)',
                      hintText: 'e.g. XXXXXXXXXX906 or ****4102',
                      helperText: 'Leave blank to use as the default account for this bank.',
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
                  FilledButton(onPressed: _save, child: const Text('Save')),
                ],
              ),
            ),
    );
  }
}
