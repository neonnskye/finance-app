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

/// Screen for creating a new variable expense budget category, matching
/// Figma `02A - Create Budget Category` adapted to Dhare's NewUI theme.
class CreateBudgetCategoryView extends StatefulWidget {
  /// Creates a [CreateBudgetCategoryView].
  const CreateBudgetCategoryView({
    super.key,
    required this.viewModel,
    this.onOpenProfile,
  });

  /// Shared budget ViewModel used for validation, persistence, and live
  /// available-to-assign calculation.
  final MonthlyBudgetViewModel viewModel;

  /// Optional callback when tapping the Profile bottom navigation tab.
  final VoidCallback? onOpenProfile;

  @override
  State<CreateBudgetCategoryView> createState() =>
      _CreateBudgetCategoryViewState();
}

class _CreateBudgetCategoryViewState extends State<CreateBudgetCategoryView> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();

  BudgetCategoryGroup _selectedGroup = BudgetCategoryGroup.needs;
  BudgetCategoryIconOption _selectedIcon =
      BudgetCategoryPresets.iconOptions.first;
  BudgetCategoryColorOption _selectedColor =
      BudgetCategoryPresets.colorOptions.first;

  String? _nameError;
  String? _amountError;
  String? _submitError;
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _handleNameChanged(String value) {
    if (_nameError == null && _submitError == null) {
      return;
    }
    setState(() {
      _nameError = widget.viewModel.validateNewCategoryName(value);
      _submitError = null;
    });
  }

  void _handleAmountChanged(String value) {
    setState(() {
      if (_amountError != null) {
        _amountError = widget.viewModel.validateNewCategoryAmountText(value);
      }
      _submitError = null;
    });
  }

  Future<void> _handleSaveCategory() async {
    if (_isSaving) {
      return;
    }
    final String? nameError = widget.viewModel.validateNewCategoryName(
      _nameController.text,
    );
    final String? amountError = widget.viewModel.validateNewCategoryAmountText(
      _amountController.text,
    );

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
        .createBudgetCategory(
          name: _nameController.text,
          group: _selectedGroup,
          iconName: _selectedIcon.iconName,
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

  void _handleAdvancedSettingsTap() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Advanced category settings will be available in a later milestone.',
          ),
        ),
      );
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
                final int availableMinor = vm.remainingToAllocateMinor;
                final bool isOverAllocated = availableMinor < 0;
                final String availableLabel = isOverAllocated
                    ? '-${MoneyFormatter.formatWithCodeMinor(availableMinor.abs(), vm.currency)}'
                    : MoneyFormatter.formatWithCodeMinor(
                        availableMinor,
                        vm.currency,
                      );
                final int? typedMinor = vm.parseRequiredNonNegativeMinor(
                  _amountController.text,
                );
                final bool exceedsAvailable =
                    typedMinor != null &&
                    availableMinor >= 0 &&
                    typedMinor > availableMinor;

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
                          title: 'Create Budget Category',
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
                          // 1. Available to Assign Banner
                          _AvailableToAssignBanner(
                            amountLabel: availableLabel,
                            isOverAllocated: isOverAllocated,
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // 2. Category Information Card
                          SquircleInsetCard(
                            radius: 20,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Category Information',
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
                                      'create_category_name_input',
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
                                      hintText: 'e.g., Fitness',
                                      hintStyle: textTheme.bodyMedium?.copyWith(
                                        color: colorScheme.onSurfaceVariant
                                            .withValues(alpha: 0.7),
                                      ),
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

                                  // Category Group Chips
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
                                        _CategoryGroupChip(
                                          group: group,
                                          isSelected: group == _selectedGroup,
                                          onTap: () => setState(
                                            () => _selectedGroup = group,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 18),

                                  // Category Icon Picker (6 exact Figma icons)
                                  Text(
                                    'Category Icon',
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
                                        _CategoryIconTile(
                                          option: option,
                                          isSelected:
                                              option.iconName ==
                                              _selectedIcon.iconName,
                                          selectedBorderColor:
                                              parseCategoryHexColor(
                                                _selectedColor.colorHex,
                                              ),
                                          onTap: () => setState(
                                            () => _selectedIcon = option,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 18),

                                  // Category Color Swatches
                                  Text(
                                    'Category Color',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 10,
                                    children: [
                                      for (final BudgetCategoryColorOption color
                                          in BudgetCategoryPresets.colorOptions)
                                        _CategoryColorSwatch(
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

                          // 3. Budget Allocation Card
                          SquircleInsetCard(
                            radius: 20,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Budget Allocation',
                                    style: textTheme.titleSmall?.copyWith(
                                      color: colorScheme.onSurface,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Assigned Amount (${vm.currency.code})',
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
                                              'create_category_amount_input',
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
                                                  color: AppColors.lime,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                            decoration: InputDecoration(
                                              hintText: '0',
                                              hintStyle: textTheme.titleMedium
                                                  ?.copyWith(
                                                    color: AppColors.lime
                                                        .withValues(
                                                          alpha: 0.45,
                                                        ),
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                              border: InputBorder.none,
                                              isDense: true,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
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
                                  ] else if (!vm.hasValidMonthlyIncome) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      MonthlyBudgetViewModel
                                          .missingMonthlyIncomeMessage,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: AppColors.darkError,
                                      ),
                                    ),
                                  ] else if (exceedsAvailable) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      availableMinor <= 0
                                          ? MonthlyBudgetViewModel
                                                .insufficientAvailableBalanceMessage
                                          : 'Exceeds available to assign by '
                                                '${MoneyFormatter.formatWithCodeMinor(typedMinor - availableMinor, vm.currency)}.',
                                      style: textTheme.labelSmall?.copyWith(
                                        color: const Color(0xFFFBBF24),
                                      ),
                                    ),
                                  ],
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

                          // 4. Primary CTA: Add Category
                          FilledButton(
                            key: const ValueKey<String>(
                              'submit_create_category_button',
                            ),
                            onPressed: _isSaving ? null : _handleSaveCategory,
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
                                    'Add Category',
                                    style: textTheme.titleMedium?.copyWith(
                                      color: AppColors.onLime,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 12),

                          // 5. Secondary Button: Advanced setting
                          FilledButton(
                            onPressed: _handleAdvancedSettingsTap,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.darkCardSurface,
                              foregroundColor: colorScheme.onSurface,
                              minimumSize: const Size.fromHeight(52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(
                                  color: AppColors.darkCardBorder,
                                ),
                              ),
                            ),
                            child: Text(
                              'Advanced setting',
                              style: textTheme.titleSmall?.copyWith(
                                color: colorScheme.onSurface,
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

class _AvailableToAssignBanner extends StatelessWidget {
  const _AvailableToAssignBanner({
    required this.amountLabel,
    required this.isOverAllocated,
  });

  final String amountLabel;
  final bool isOverAllocated;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: isOverAllocated ? AppColors.darkError : AppColors.lime,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Available to Assign:',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelLarge?.copyWith(
                  color: AppColors.onLime,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              amountLabel,
              style: textTheme.titleSmall?.copyWith(
                color: AppColors.onLime,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryGroupChip extends StatelessWidget {
  const _CategoryGroupChip({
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
        key: ValueKey<String>('category_group_${group.name}'),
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

class _CategoryIconTile extends StatelessWidget {
  const _CategoryIconTile({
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
          key: ValueKey<String>('category_icon_${option.iconName}'),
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

class _CategoryColorSwatch extends StatelessWidget {
  const _CategoryColorSwatch({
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
        key: ValueKey<String>('category_color_${option.name.toLowerCase()}'),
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
