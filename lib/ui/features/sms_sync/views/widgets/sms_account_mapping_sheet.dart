import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../sms_parser/domain/models/sms_bank_format.dart';
import '../../../../core/theme/app_theme.dart';

/// Validated submission payload returned by [SmsAccountMappingSheet].
class SmsAccountMappingFormResult {
  /// Creates an [SmsAccountMappingFormResult].
  const SmsAccountMappingFormResult({
    required this.bankFormat,
    required this.accountId,
    this.accountReference,
    required this.allowAutoSync,
  });

  /// Selected [SmsBankFormat.name] key.
  final String bankFormat;

  /// Target Dhare account ID.
  final String accountId;

  /// Optional masked account reference (blank means bank-wide default).
  final String? accountReference;

  /// Whether matching SMS messages may auto-record to this account.
  final bool allowAutoSync;
}

/// Bottom sheet for adding or updating a bank-SMS-to-account mapping rule.
class SmsAccountMappingSheet extends StatefulWidget {
  /// Creates an [SmsAccountMappingSheet].
  const SmsAccountMappingSheet({super.key, required this.accounts});

  /// Existing Dhare accounts available for linking.
  final List<Account> accounts;

  @override
  State<SmsAccountMappingSheet> createState() => _SmsAccountMappingSheetState();
}

class _SmsAccountMappingSheetState extends State<SmsAccountMappingSheet> {
  static final List<SmsBankFormat> _knownBanks = SmsBankFormat.values
      .where((SmsBankFormat format) => format.isKnown)
      .toList(growable: false);

  final TextEditingController _referenceController = TextEditingController();
  late SmsBankFormat _selectedBank;
  String? _selectedAccountId;
  bool _allowAutoSync = false;

  @override
  void initState() {
    super.initState();
    _selectedBank = _knownBanks.first;
    _selectedAccountId = widget.accounts.isNotEmpty
        ? widget.accounts.first.id
        : null;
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
        bankFormat: _selectedBank.name,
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
                  'Add Bank Account Mapping',
                  style: textTheme.titleLarge?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Create at least one bank or cash account before linking SMS formats.',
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
                    'Add Bank Account Mapping',
                    style: textTheme.titleLarge?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<SmsBankFormat>(
                    initialValue: _selectedBank,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Bank SMS Format',
                      border: OutlineInputBorder(),
                    ),
                    items: _knownBanks
                        .map(
                          (SmsBankFormat format) =>
                              DropdownMenuItem<SmsBankFormat>(
                                value: format,
                                child: Text(format.bankName),
                              ),
                        )
                        .toList(growable: false),
                    onChanged: (SmsBankFormat? value) {
                      if (value != null) {
                        setState(() => _selectedBank = value);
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
                  FilledButton(
                    onPressed: _save,
                    child: const Text('Save Mapping'),
                  ),
                ],
              ),
            ),
    );
  }
}
