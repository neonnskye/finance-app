import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/merchant_category_rule_repository.dart';
import '../../../../sms_parser/domain/services/smart_categorizer.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../../core/widgets/frosted_subpage_top_bar.dart';
import '../../../core/widgets/section_label.dart';
import '../../../core/widgets/squircle_inset_card.dart';

/// Settings screen for managing 3-tier Smart SMS Categorization:
/// Tier 3 (OpenRouter AI fallback), Tier 2 (local Sri Lankan merchant map),
/// and Tier 1 (learned user merchant → category rules).
class SmartCategorizationSettingsView extends StatefulWidget {
  /// Creates a [SmartCategorizationSettingsView].
  const SmartCategorizationSettingsView({
    super.key,
    required this.ruleRepository,
    required this.smartCategorizer,
    this.onRulesChanged,
  });

  /// Repository storing learned merchant rules and AI fallback preference.
  final MerchantCategoryRuleRepository ruleRepository;

  /// Smart categorizer exposing keyword counts and OpenRouter config status.
  final SmartCategorizer smartCategorizer;

  /// Optional callback invoked whenever rules are added, updated, or deleted.
  final VoidCallback? onRulesChanged;

  @override
  State<SmartCategorizationSettingsView> createState() =>
      _SmartCategorizationSettingsViewState();
}

class _SmartCategorizationSettingsViewState
    extends State<SmartCategorizationSettingsView> {
  bool _isLoading = true;
  bool _aiEnabled = true;
  int _localKeywordCount = 0;
  List<MerchantCategoryRuleItem> _rules = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final List<Object> results = await Future.wait([
      widget.smartCategorizer.isAiCategorizationEnabled(),
      widget.smartCategorizer.getLocalKeywordCount(),
      widget.ruleRepository.getAllRules(),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _aiEnabled = results[0] as bool;
      _localKeywordCount = results[1] as int;
      _rules = results[2] as List<MerchantCategoryRuleItem>;
      _isLoading = false;
    });
  }

  Future<void> _toggleAiFallback(bool value) async {
    setState(() {
      _aiEnabled = value;
    });
    await widget.smartCategorizer.setAiCategorizationEnabled(value);
  }

  Future<void> _openAddRuleDialog() async {
    final _RuleDialogResult? result = await showDialog<_RuleDialogResult>(
      context: context,
      builder: (BuildContext context) => const _AddOrEditRuleDialog(),
    );
    if (!mounted || result == null) {
      return;
    }
    await widget.ruleRepository.saveRule(
      merchantOrDescription: result.merchantKeyword,
      categoryName: result.categoryName,
    );
    widget.onRulesChanged?.call();
    await _loadData();
  }

  Future<void> _editRuleCategory(MerchantCategoryRuleItem rule) async {
    final _RuleDialogResult? result = await showDialog<_RuleDialogResult>(
      context: context,
      builder: (BuildContext context) => _AddOrEditRuleDialog(
        initialMerchant: rule.merchantKey,
        initialCategory:
            SmartCategorizer.normalizeCategoryName(rule.categoryName) ??
            'Other',
        isEditingExisting: true,
      ),
    );
    if (!mounted || result == null) {
      return;
    }
    await widget.ruleRepository.saveRule(
      merchantOrDescription: rule.merchantKey,
      categoryName: result.categoryName,
    );
    widget.onRulesChanged?.call();
    await _loadData();
  }

  Future<void> _deleteRule(MerchantCategoryRuleItem rule) async {
    await widget.ruleRepository.deleteRule(rule.merchantKey);
    widget.onRulesChanged?.call();
    await _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      body: Stack(
        children: [
          const AtmosphericLimeGlow(height: 260, alpha: 0.24),
          SafeArea(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      12,
                      AppSpacing.md,
                      AppSpacing.xl,
                    ),
                    children: [
                      const FrostedSubpageTopBar(title: 'Smart Categorization'),
                      const SizedBox(height: AppSpacing.md),
                      const SectionLabel(title: 'AI CATEGORIZATION'),
                      const SizedBox(height: 10),
                      SquircleInsetCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SwitchListTile(
                              value: _aiEnabled,
                              activeThumbColor: AppColors.onLime,
                              activeTrackColor: AppColors.lime,
                              onChanged: _toggleAiFallback,
                              title: Text(
                                'AI Categorization',
                                style: textTheme.titleSmall?.copyWith(
                                  color: colorScheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                _aiEnabled
                                    ? 'Automatically categorize unknown '
                                          'merchants'
                                    : 'Off — unknown merchants saved as Other',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const SectionLabel(title: 'LOCAL MERCHANT MAP'),
                      const SizedBox(height: 10),
                      SquircleInsetCard(
                        child: ListTile(
                          leading: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: AppColors.lime.withValues(alpha: 0.14),
                              shape: AppShapes.squircle(12),
                            ),
                            child: const SizedBox(
                              width: 40,
                              height: 40,
                              child: Icon(
                                Icons.storefront_rounded,
                                color: AppColors.lime,
                                size: 20,
                              ),
                            ),
                          ),
                          title: Text(
                            'Built-in Sri Lankan Merchants',
                            style: textTheme.titleSmall?.copyWith(
                              color: colorScheme.onSurface,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            '$_localKeywordCount local merchants ready',
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const SectionLabel(title: 'LEARNED MERCHANT RULES'),
                          TextButton.icon(
                            onPressed: _openAddRuleDialog,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.lime,
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Add Rule'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (_rules.isEmpty)
                        SquircleInsetCard(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.auto_awesome_outlined,
                                  color: colorScheme.onSurfaceVariant,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    'Confirming a category in SMS Review '
                                    'automatically teaches the app',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        SquircleInsetCard(
                          child: Column(
                            children: [
                              for (int i = 0; i < _rules.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 1,
                                    indent: AppSpacing.md,
                                    endIndent: AppSpacing.md,
                                    color: Colors.white.withValues(alpha: 0.06),
                                  ),
                                _LearnedRuleRow(
                                  rule: _rules[i],
                                  onTap: () => _editRuleCategory(_rules[i]),
                                  onDelete: () => _deleteRule(_rules[i]),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _LearnedRuleRow extends StatelessWidget {
  const _LearnedRuleRow({
    required this.rule,
    required this.onTap,
    required this.onDelete,
  });

  final MerchantCategoryRuleItem rule;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return ListTile(
      onTap: onTap,
      title: Text(
        rule.merchantKey,
        style: textTheme.titleSmall?.copyWith(
          color: colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: AppColors.lime.withValues(alpha: 0.14),
              shape: AppShapes.squircle(
                8,
                side: BorderSide(color: AppColors.lime.withValues(alpha: 0.35)),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Text(
                rule.categoryName,
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.lime,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
      trailing: IconButton(
        onPressed: onDelete,
        tooltip: 'Delete rule',
        icon: Icon(
          Icons.delete_outline_rounded,
          color: colorScheme.onSurfaceVariant,
          size: 20,
        ),
      ),
    );
  }
}

class _RuleDialogResult {
  const _RuleDialogResult({
    required this.merchantKeyword,
    required this.categoryName,
  });

  final String merchantKeyword;
  final String categoryName;
}

class _AddOrEditRuleDialog extends StatefulWidget {
  const _AddOrEditRuleDialog({
    this.initialMerchant = '',
    this.initialCategory = 'Groceries',
    this.isEditingExisting = false,
  });

  final String initialMerchant;
  final String initialCategory;
  final bool isEditingExisting;

  @override
  State<_AddOrEditRuleDialog> createState() => _AddOrEditRuleDialogState();
}

class _AddOrEditRuleDialogState extends State<_AddOrEditRuleDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _merchantController;
  late String _selectedCategory;

  @override
  void initState() {
    super.initState();
    _merchantController = TextEditingController(text: widget.initialMerchant);
    _selectedCategory = widget.initialCategory;
  }

  @override
  void dispose() {
    _merchantController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    Navigator.of(context).pop(
      _RuleDialogResult(
        merchantKeyword: _merchantController.text.trim(),
        categoryName: _selectedCategory,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      backgroundColor: colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(20),
      title: Text(widget.isEditingExisting ? 'Edit Rule' : 'Add Merchant Rule'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _merchantController,
              enabled: !widget.isEditingExisting,
              decoration: InputDecoration(
                labelText: 'Merchant Keyword',
                hintText: 'e.g., keells super',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (String? value) {
                if (value == null ||
                    MerchantCategoryRuleRepository.normalizeMerchantKey(value)
                        .isEmpty) {
                  return 'Enter a merchant keyword.';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<String>(
              initialValue: _selectedCategory,
              dropdownColor: colorScheme.surfaceContainerHigh,
              decoration: InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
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
                    _selectedCategory = value;
                  });
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.lime,
            foregroundColor: AppColors.onLime,
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
