import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/category.dart';
import '../../../../domain/models/monthly_budget_summary.dart';
import '../../../core/formatters/money_formatter.dart';
import '../../../core/formatters/thousands_separator_input_formatter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../../core/widgets/frosted_subpage_top_bar.dart';
import '../../../core/widgets/squircle_inset_card.dart';
import '../view_models/monthly_budget_view_model.dart';

/// Screen for editing an existing variable expense budget category, matching
/// Figma `02B - Edit Budget Category` in Dhare's dark NewUI design system.
class EditBudgetCategoryView extends StatefulWidget {
  /// Creates an [EditBudgetCategoryView].
  const EditBudgetCategoryView({
    super.key,
    required this.viewModel,
    required this.initialProgress,
    this.onOpenProfile,
  });

  /// Shared budget ViewModel used for validation, persistence, and live
  /// available-to-allocate checks.
  final MonthlyBudgetViewModel viewModel;

  /// Initial snapshot of the category being edited and its monthly spending.
  final CategoryBudgetProgress initialProgress;

  /// Optional callback when tapping the Profile bottom navigation tab.
  final VoidCallback? onOpenProfile;

  @override
  State<EditBudgetCategoryView> createState() => _EditBudgetCategoryViewState();
}

class _EditBudgetCategoryViewState extends State<EditBudgetCategoryView> {
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;

  late BudgetCategoryGroup _selectedGroup;
  late String _selectedIconName;
  late BudgetCategoryColorOption _selectedColor;

  String? _nameError;
  String? _amountError;
  String? _submitError;
  bool _isSaving = false;

  CategoryItem get _category => widget.initialProgress.category;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: _category.name);
    _amountController = TextEditingController(
      text: MoneyFormatter.formatMinorNumber(
        widget.initialProgress.assignedMinor,
        widget.viewModel.currency,
      ),
    );
    _selectedGroup = BudgetCategoryGroup.fromSubtitle(_category.subtitle);
    _selectedIconName = _category.iconName;
    _selectedColor = _resolveInitialColorOption(_category);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  BudgetCategoryColorOption _resolveInitialColorOption(CategoryItem category) {
    final String normalizedHex = category.colorHex.trim().toUpperCase();
    for (final BudgetCategoryColorOption option
        in BudgetCategoryPresets.colorOptions) {
      if (option.colorHex.toUpperCase() == normalizedHex) {
        return option;
      }
    }
    return BudgetCategoryPresets.colorOptions.first;
  }

  void _handleNameChanged(String value) {
    if (_nameError == null && _submitError == null) {
      return;
    }
    setState(() {
      _nameError = widget.viewModel.validateNewCategoryName(
        value,
        excludingCategoryId: _category.id,
      );
      _submitError = null;
    });
  }

  void _handleAmountChanged(String value) {
    setState(() {
      if (_amountError != null) {
        _amountError = widget.viewModel.validateEditedCategoryAmountText(
          _category.id,
          value,
        );
      }
      _submitError = null;
    });
  }

  Future<void> _handleSaveChanges() async {
    if (_isSaving) {
      return;
    }
    final String? nameError = widget.viewModel.validateNewCategoryName(
      _nameController.text,
      excludingCategoryId: _category.id,
    );
    final String? amountError = widget.viewModel
        .validateEditedCategoryAmountText(_category.id, _amountController.text);

    if (nameError != null || amountError != null) {
      setState(() {
        _nameError = nameError;
        _amountError = amountError;
        _submitError = null;
      });
      return;
    }

    setState(() {
      _nameError = null;
      _amountError = null;
      _submitError = null;
      _isSaving = true;
    });

    final CreateBudgetCategoryResult result = await widget.viewModel
        .updateBudgetCategory(
          categoryId: _category.id,
          name: _nameController.text,
          group: _selectedGroup,
          iconName: _selectedIconName,
          colorOption: _selectedColor,
          rawAssignedAmount: _amountController.text,
        );

    if (!mounted) {
      return;
    }

    if (result.isSuccess) {
      Navigator.of(context).pop(result.category);
      return;
    }

    setState(() {
      _isSaving = false;
      _submitError = result.errorMessage;
    });
  }

  Future<void> _handleDeleteCategory() async {
    if (_isSaving) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Delete Budget Category'),
          content: Text(
            'Remove "${_category.name}" from your monthly budget categories? '
            'Existing transactions will remain in your ledger.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.darkError,
                foregroundColor: Colors.white,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    setState(() {
      _isSaving = true;
      _submitError = null;
    });

    final String? error = await widget.viewModel.deleteBudgetCategory(
      _category.id,
    );

    if (!mounted) {
      return;
    }

    if (error == null) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _isSaving = false;
      _submitError = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.budget,
        onTabSelected: (AppNavTab tab) {
          if (tab == AppNavTab.overview) {
            Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
          } else if (tab == AppNavTab.profile) {
            widget.onOpenProfile?.call();
          }
        },
      ),
      body: Stack(
        children: [
          const AtmosphericLimeGlow(height: 260, alpha: 0.24),
          SafeArea(
            child: ListenableBuilder(
              listenable: widget.viewModel,
              builder: (BuildContext context, Widget? child) {
                final MonthlyBudgetViewModel vm = widget.viewModel;
                final int usedMinor = widget.initialProgress.usedMinor;
                final int previewAssignedMinor =
                    vm.parseRequiredNonNegativeMinor(_amountController.text) ??
                    widget.initialProgress.assignedMinor;
                final int previewAvailableMinor =
                    previewAssignedMinor - usedMinor;
                final bool isOverBudget = previewAvailableMinor < 0;
                final double previewProgress = previewAssignedMinor <= 0
                    ? (usedMinor > 0 ? 1.0 : 0.0)
                    : (usedMinor / previewAssignedMinor).clamp(0.0, 1.0);
                final int maxAllocatableMinor = vm
                    .maxAllocatableForCategoryMinor(_category.id);

                final String usedLabel = MoneyFormatter.formatWithCodeMinor(
                  usedMinor,
                  vm.currency,
                );
                final String availableLabel = isOverBudget
                    ? '-${MoneyFormatter.formatWithCodeMinor(previewAvailableMinor.abs(), vm.currency)}'
                    : MoneyFormatter.formatWithCodeMinor(
                        previewAvailableMinor,
                        vm.currency,
                      );
                final Color accentColor = parseCategoryHexColor(
                  _selectedColor.colorHex,
                );

                return CustomScrollView(
                  slivers: [
                    const SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        12,
                        AppSpacing.md,
                        AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: FrostedSubpageTopBar(
                          title: 'Edit Budget Category',
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        0,
                        AppSpacing.md,
                        AppSpacing.xl,
                      ),
                      sliver: SliverList.list(
                        children: [
                          // 1. Category Details Card
                          SquircleInsetCard(
                            radius: 20,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Category Details',
                                    style: textTheme.titleSmall?.copyWith(
                                      color: colorScheme.onSurface,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 14),

                                  // Category Name
                                  Text(
                                    'Category Name',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    key: const ValueKey<String>(
                                      'edit_category_name_input',
                                    ),
                                    controller: _nameController,
                                    textInputAction: TextInputAction.next,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    onChanged: _handleNameChanged,
                                    style: textTheme.titleSmall?.copyWith(
                                      color: colorScheme.onSurface,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    decoration: InputDecoration(
                                      filled: true,
                                      fillColor: AppColors.darkSurfaceElevated,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 14,
                                          ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                          color: _nameError != null
                                              ? AppColors.darkError
                                              : AppColors.darkCardBorder,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                          color: _nameError != null
                                              ? AppColors.darkError
                                              : AppColors.lime,
                                          width: 1.6,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_nameError != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      _nameError!,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: AppColors.darkError,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),

                                  // Category Group
                                  Text(
                                    'Category Group',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final BudgetCategoryGroup group
                                          in BudgetCategoryGroup.values)
                                        _EditGroupChip(
                                          group: group,
                                          isSelected: group == _selectedGroup,
                                          onTap: () => setState(
                                            () => _selectedGroup = group,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 18),

                                  // Icon & Color
                                  Text(
                                    'Icon & Color',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: [
                                      for (final BudgetCategoryIconOption option
                                          in BudgetCategoryPresets.iconOptions)
                                        _EditIconTile(
                                          option: option,
                                          isSelected:
                                              option.iconName ==
                                              _selectedIconName,
                                          selectedBorderColor: accentColor,
                                          onTap: () => setState(
                                            () => _selectedIconName =
                                                option.iconName,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 10,
                                    children: [
                                      for (final BudgetCategoryColorOption color
                                          in BudgetCategoryPresets.colorOptions)
                                        _EditColorSwatch(
                                          option: color,
                                          isSelected:
                                              color.colorHex ==
                                              _selectedColor.colorHex,
                                          onTap: () => setState(
                                            () => _selectedColor = color,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // 2. Budget Allocation & Status Card
                          SquircleInsetCard(
                            radius: 20,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Budget Allocation & Status',
                                    style: textTheme.titleSmall?.copyWith(
                                      color: colorScheme.onSurface,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Assign Amount',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    decoration: BoxDecoration(
                                      color: AppColors.darkSurfaceElevated,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: _amountError != null
                                            ? AppColors.darkError
                                            : AppColors.lime,
                                        width: 1.5,
                                      ),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        Text(
                                          vm.currency.code,
                                          style: textTheme.titleSmall?.copyWith(
                                            color: AppColors.lime,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Expanded(
                                          child: TextField(
                                            key: const ValueKey<String>(
                                              'edit_category_amount_input',
                                            ),
                                            controller: _amountController,
                                            keyboardType:
                                                const TextInputType.numberWithOptions(
                                                  decimal: true,
                                                ),
                                            inputFormatters: [
                                              ThousandsSeparatorInputFormatter(
                                                maxDecimalDigits:
                                                    vm.currency.decimalDigits,
                                                allowNegative: false,
                                                allowInvalidPassthrough: true,
                                              ),
                                            ],
                                            textAlign: TextAlign.end,
                                            onChanged: _handleAmountChanged,
                                            style: textTheme.titleMedium
                                                ?.copyWith(
                                                  color: colorScheme.onSurface,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                            decoration: const InputDecoration(
                                              border: InputBorder.none,
                                              isDense: true,
                                              contentPadding:
                                                  EdgeInsets.symmetric(
                                                    vertical: 12,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_amountError != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      _amountError!,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: AppColors.darkError,
                                      ),
                                    ),
                                  ] else if (vm.effectiveMonthlyIncomeMinor >
                                      0) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Max allocatable: '
                                      '${MoneyFormatter.formatWithCodeMinor(maxAllocatableMinor < 0 ? 0 : maxAllocatableMinor, vm.currency)}',
                                      style: textTheme.labelSmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 14),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _AllocationStatusTile(
                                          label: 'Used Amount (Spent)',
                                          value: usedLabel,
                                          labelColor: const Color(0xFFFBBF24),
                                          backgroundColor: const Color(
                                            0xFF241D12,
                                          ),
                                          borderColor: const Color(0xFFFBBF24)
                                              .withValues(alpha: 0.25),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: _AllocationStatusTile(
                                          label: 'Available (Remaining)',
                                          value: availableLabel,
                                          labelColor: isOverBudget
                                              ? AppColors.darkError
                                              : AppColors.lime,
                                          backgroundColor: isOverBudget
                                              ? const Color(0xFF2B1316)
                                              : const Color(0xFF17260D),
                                          borderColor:
                                              (isOverBudget
                                                      ? AppColors.darkError
                                                      : AppColors.lime)
                                                  .withValues(alpha: 0.28),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: LinearProgressIndicator(
                                      value: previewProgress,
                                      minHeight: 6,
                                      backgroundColor: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        isOverBudget
                                            ? AppColors.darkError
                                            : accentColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          if (_submitError != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              _submitError!,
                              textAlign: TextAlign.center,
                              style: textTheme.labelMedium?.copyWith(
                                color: AppColors.darkError,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],

                          const SizedBox(height: 20),

                          // 3. Primary CTA: Save Changes
                          FilledButton(
                            key: const ValueKey<String>(
                              'save_edit_category_button',
                            ),
                            onPressed: _isSaving ? null : _handleSaveChanges,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.lime,
                              foregroundColor: AppColors.onLime,
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: AppColors.onLime,
                                    ),
                                  )
                                : Text(
                                    'Save Changes',
                                    style: textTheme.titleMedium?.copyWith(
                                      color: AppColors.onLime,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 12),

                          // 4. Destructive Action: Delete Category
                          FilledButton(
                            key: const ValueKey<String>(
                              'delete_edit_category_button',
                            ),
                            onPressed: _isSaving ? null : _handleDeleteCategory,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF281417),
                              foregroundColor: AppColors.darkError,
                              minimumSize: const Size.fromHeight(52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                  color: AppColors.darkError.withValues(
                                    alpha: 0.32,
                                  ),
                                ),
                              ),
                            ),
                            child: Text(
                              'Delete Category',
                              style: textTheme.titleSmall?.copyWith(
                                color: AppColors.darkError,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AllocationStatusTile extends StatelessWidget {
  const _AllocationStatusTile({
    required this.label,
    required this.value,
    required this.labelColor,
    required this.backgroundColor,
    required this.borderColor,
  });

  final String label;
  final String value;
  final Color labelColor;
  final Color backgroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: labelColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleSmall?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _EditGroupChip extends StatelessWidget {
  const _EditGroupChip({
    required this.group,
    required this.isSelected,
    required this.onTap,
  });

  final BudgetCategoryGroup group;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: isSelected
          ? AppColors.lime.withValues(alpha: 0.14)
          : AppColors.darkSurfaceElevated,
      shape: StadiumBorder(
        side: BorderSide(
          color: isSelected ? AppColors.lime : AppColors.darkCardBorder,
          width: isSelected ? 1.4 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey<String>('edit_category_group_${group.name}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            group.label,
            style: textTheme.labelMedium?.copyWith(
              color: isSelected ? AppColors.lime : colorScheme.onSurfaceVariant,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _EditIconTile extends StatelessWidget {
  const _EditIconTile({
    required this.option,
    required this.isSelected,
    required this.selectedBorderColor,
    required this.onTap,
  });

  final BudgetCategoryIconOption option;
  final bool isSelected;
  final Color selectedBorderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color accentColor = parseCategoryHexColor(option.accentHex);
    final Color badgeColor = parseCategoryHexColor(option.badgeBackgroundHex);

    return Semantics(
      button: true,
      selected: isSelected,
      label: option.semanticLabel,
      child: Material(
        color: badgeColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isSelected
                ? selectedBorderColor
                : accentColor.withValues(alpha: 0.45),
            width: isSelected ? 2.4 : 1.2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey<String>('edit_category_icon_${option.iconName}'),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(
              categoryIconFromName(option.iconName),
              color: accentColor,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}

class _EditColorSwatch extends StatelessWidget {
  const _EditColorSwatch({
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  final BudgetCategoryColorOption option;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color swatchColor = parseCategoryHexColor(option.colorHex);

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${option.name} color',
      child: InkWell(
        key: ValueKey<String>(
          'edit_category_color_${option.name.toLowerCase()}',
        ),
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: swatchColor,
            border: isSelected
                ? Border.all(color: Colors.white, width: 2.8)
                : Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                    width: 1,
                  ),
          ),
        ),
      ),
    );
  }
}
