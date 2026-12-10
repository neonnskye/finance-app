import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/currency.dart';
import '../../../../core/theme/app_theme.dart';

class AddAccountResult {
  const AddAccountResult({
    required this.name,
    required this.balanceMinor,
    required this.currency,
    required this.type,
    required this.color,
    this.subtitle,
    this.isPrimary = false,
  });

  final String name;
  final int balanceMinor;
  final Currency currency;
  final AccountType type;
  final Color color;
  final String? subtitle;
  final bool isPrimary;
}

class AddAccountSheet extends StatefulWidget {
  const AddAccountSheet({super.key, this.initialName, this.initialSubtitle});

  final String? initialName;
  final String? initialSubtitle;

  @override
  State<AddAccountSheet> createState() => _AddAccountSheetState();
}

class _AddAccountSheetState extends State<AddAccountSheet> {
  static const List<Color> _palette = [
    Color(0xFF0077C8),
    Color(0xFFF59E0B),
    Color(0xFF2563EB),
    Color(0xFFB45309),
    Color(0xFF10B981),
    Color(0xFF8B5CF6),
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _subtitleController = TextEditingController();
  final TextEditingController _balanceController = TextEditingController();

  AccountType _type = AccountType.bank;
  Currency _currency = Currency.lkr;
  Color _selectedColor = _palette.first;
  bool _isPrimary = false;

  @override
  void initState() {
    super.initState();
    final String? initialName = widget.initialName?.trim();
    if (initialName != null && initialName.isNotEmpty) {
      _nameController.text = initialName;
    }
    final String? initialSubtitle = widget.initialSubtitle?.trim();
    if (initialSubtitle != null && initialSubtitle.isNotEmpty) {
      _subtitleController.text = initialSubtitle;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _subtitleController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final int balanceMinor = _currency.parseMinorUnits(_balanceController.text);
    Navigator.of(context).pop(
      AddAccountResult(
        name: _nameController.text.trim(),
        subtitle: _subtitleController.text.trim().isEmpty
            ? null
            : _subtitleController.text.trim(),
        balanceMinor: balanceMinor,
        currency: _currency,
        type: _type,
        color: _selectedColor,
        isPrimary: _isPrimary,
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
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.outlineVariant,
                    borderRadius: const BorderRadius.all(Radius.circular(999)),
                  ),
                  child: const SizedBox(width: 40, height: 4),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Add Account',
                style: textTheme.titleLarge?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: _TypeOption(
                      label: 'Bank Account',
                      icon: Icons.account_balance,
                      selected: _type == AccountType.bank,
                      onTap: () => setState(() => _type = AccountType.bank),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _TypeOption(
                      label: 'Cash Wallet',
                      icon: Icons.account_balance_wallet_rounded,
                      selected: _type == AccountType.cash,
                      onTap: () => setState(() => _type = AccountType.cash),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _nameController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Account name',
                  hintText: 'e.g. Hatton National Bank',
                  border: OutlineInputBorder(),
                ),
                validator: (String? value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter an account name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _subtitleController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Details (optional)',
                  hintText: 'e.g. Savings •••• 3319',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _balanceController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Balance',
                        hintText: '0.00',
                        border: OutlineInputBorder(),
                      ),
                      validator: (String? value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Enter a balance';
                        }
                        if (_currency.tryParseMinorUnits(value) == null) {
                          return 'Enter a valid number (max ${_currency.decimalDigits} decimals)';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: DropdownButtonFormField<Currency>(
                      initialValue: _currency,
                      decoration: const InputDecoration(
                        labelText: 'Currency',
                        border: OutlineInputBorder(),
                      ),
                      items: Currency.values
                          .map(
                            (Currency currency) => DropdownMenuItem<Currency>(
                              value: currency,
                              child: Text(currency.code),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (Currency? value) {
                        if (value != null) {
                          setState(() => _currency = value);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Accent Color',
                style: textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 12,
                children: _palette
                    .map(
                      (Color color) => GestureDetector(
                        onTap: () => setState(() => _selectedColor = color),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _selectedColor == color
                                  ? colorScheme.primary
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                          child: const SizedBox(width: 32, height: 32),
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Set as primary account',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface,
                  ),
                ),
                value: _isPrimary,
                onChanged: (bool value) => setState(() => _isPrimary = value),
              ),
              const SizedBox(height: AppSpacing.md),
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
                child: const Text('Save Account'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeOption extends StatelessWidget {
  const _TypeOption({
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
