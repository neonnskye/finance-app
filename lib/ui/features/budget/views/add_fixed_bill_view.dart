import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/category.dart';
import '../../../../domain/models/monthly_budget_summary.dart';
import '../../../core/formatters/thousands_separator_input_formatter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../../core/widgets/frosted_subpage_top_bar.dart';
import '../../../core/widgets/squircle_inset_card.dart';
import '../view_models/monthly_budget_view_model.dart';

/// Screen for adding a new fixed monthly bill entry, inspired by Figma
/// `03A - Add Fixed Bill` and styled with Dhare's dark NewUI theme.
class AddFixedBillView extends StatefulWidget {
  /// Creates an [AddFixedBillView].
  const AddFixedBillView({
    super.key,
    required this.viewModel,
    this.onOpenProfile,
  });

  /// Shared budget ViewModel used for validation, currency formatting, and
  /// live updates to Fixed Monthly Bills and Remaining to Allocate.
  final MonthlyBudgetViewModel viewModel;

  /// Optional callback when tapping the Profile bottom navigation tab.
  final VoidCallback? onOpenProfile;

  @override
  State<AddFixedBillView> createState() => _AddFixedBillViewState();
}

class _AddFixedBillViewState extends State<AddFixedBillView> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _billerController = TextEditingController();
  final TextEditingController _amountController = TextEditingController();

  int _selectedDueDay = FixedBillPresets.defaultDueDayOfMonth;
  FixedBillCategoryPreset _selectedCategory = FixedBillPresets.options.first;

  String? _nameError;
  String? _billerError;
  String? _amountError;
  String? _submitError;

  @override
  void dispose() {
    _nameController.dispose();
    _billerController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _handleNameChanged(String value) {
    if (_nameError == null && _submitError == null) {
      return;
    }
    setState(() {
      _nameError = widget.viewModel.validateNewFixedBillName(value);
      _submitError = null;
    });
  }

  void _handleBillerChanged(String value) {
    if (_billerError == null && _submitError == null) {
      return;
    }
    setState(() {
      _billerError = widget.viewModel.validateNewFixedBillBillerName(value);
      _submitError = null;
    });
  }

  void _handleAmountChanged(String value) {
    if (_amountError == null && _submitError == null) {
      return;
    }
    setState(() {
      _amountError = widget.viewModel.validateNewFixedBillAmountText(value);
      _submitError = null;
    });
  }

  void _handleSubmit() {
    final String? nameError = widget.viewModel.validateNewFixedBillName(
      _nameController.text,
    );
    final String? billerError = widget.viewModel.validateNewFixedBillBillerName(
      _billerController.text,
    );
    final String? amountError = widget.viewModel.validateNewFixedBillAmountText(
      _amountController.text,
    );

    if (nameError != null || billerError != null || amountError != null) {
      setState(() {
        _nameError = nameError;
        _billerError = billerError;
        _amountError = amountError;
        _submitError = null;
      });
      return;
    }

    final AddFixedBillResult result = widget.viewModel.addFixedBill(
      name: _nameController.text,
      billerName: _billerController.text,
      rawAmount: _amountController.text,
      dueDayOfMonth: _selectedDueDay,
      categoryPreset: _selectedCategory,
    );

    if (result.isSuccess) {
      Navigator.of(context).pop(result.bill);
      return;
    }

    setState(() {
      _submitError = result.errorMessage;
    });
  }

  InputDecoration _buildTextInputDecoration({
    required ColorScheme colorScheme,
    required TextTheme textTheme,
    required String hintText,
    required bool hasError,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: textTheme.bodyMedium?.copyWith(
        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
      ),
      filled: true,
      fillColor: AppColors.darkSurfaceElevated,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: hasError ? AppColors.darkError : AppColors.darkCardBorder,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: hasError ? AppColors.darkError : AppColors.lime,
          width: 1.6,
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
                final String currencyCode = widget.viewModel.currency.code;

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
                        child: FrostedSubpageTopBar(title: 'Add Fixed Bill'),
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
                          SquircleInsetCard(
                            radius: 20,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // 1. Bill Name
                                  Text(
                                    'Bill Name',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    key: const ValueKey<String>(
                                      'add_fixed_bill_name_input',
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
                                    decoration: _buildTextInputDecoration(
                                      colorScheme: colorScheme,
                                      textTheme: textTheme,
                                      hintText: 'e.g., Internet, Insurance',
                                      hasError: _nameError != null,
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

                                  // 2. Biller / Provider Name
                                  Text(
                                    'Biller / Provider Name',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    key: const ValueKey<String>(
                                      'add_fixed_bill_biller_input',
                                    ),
                                    controller: _billerController,
                                    textInputAction: TextInputAction.next,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    onChanged: _handleBillerChanged,
                                    style: textTheme.titleSmall?.copyWith(
                                      color: colorScheme.onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: _buildTextInputDecoration(
                                      colorScheme: colorScheme,
                                      textTheme: textTheme,
                                      hintText: 'e.g., SLT-Mobitel',
                                      hasError: _billerError != null,
                                    ),
                                  ),
                                  if (_billerError != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      _billerError!,
                                      style: textTheme.labelSmall?.copyWith(
                                        color: AppColors.darkError,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),

                                  // 3. Monthly Amount
                                  Text(
                                    'Monthly Amount',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    decoration: BoxDecoration(
                                      color: AppColors.darkSurfaceElevated,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: _amountError != null
                                            ? AppColors.darkError
                                            : AppColors.darkCardBorder,
                                        width: _amountError != null ? 1.5 : 1.0,
                                      ),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 2,
                                    ),
                                    child: Row(
                                      children: [
                                        Text(
                                          currencyCode,
                                          style: textTheme.titleSmall?.copyWith(
                                            color: AppColors.lime,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Expanded(
                                          child: TextField(
                                            key: const ValueKey<String>(
                                              'add_fixed_bill_amount_input',
                                            ),
                                            controller: _amountController,
                                            keyboardType:
                                                const TextInputType.numberWithOptions(
                                                  decimal: true,
                                                ),
                                            inputFormatters: [
                                              ThousandsSeparatorInputFormatter(
                                                maxDecimalDigits: widget
                                                    .viewModel
                                                    .currency
                                                    .decimalDigits,
                                                allowNegative: false,
                                                allowInvalidPassthrough: true,
                                              ),
                                            ],
                                            textInputAction:
                                                TextInputAction.done,
                                            onChanged: _handleAmountChanged,
                                            style: textTheme.titleSmall
                                                ?.copyWith(
                                                  color: colorScheme.onSurface,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                            decoration: InputDecoration(
                                              hintText: '0.00',
                                              hintStyle: textTheme.bodyMedium
                                                  ?.copyWith(
                                                    color: colorScheme
                                                        .onSurfaceVariant
                                                        .withValues(alpha: 0.7),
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
                                  ],
                                  const SizedBox(height: 16),

                                  // 4. Due Date
                                  Text(
                                    'Due Date',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  DropdownButtonFormField<int>(
                                    key: const ValueKey<String>(
                                      'add_fixed_bill_due_date_dropdown',
                                    ),
                                    initialValue: _selectedDueDay,
                                    isExpanded: true,
                                    dropdownColor:
                                        AppColors.darkSurfaceElevated,
                                    icon: Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    style: textTheme.titleSmall?.copyWith(
                                      color: colorScheme.onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    decoration: InputDecoration(
                                      filled: true,
                                      fillColor: AppColors.darkSurfaceElevated,
                                      prefixIcon: Icon(
                                        Icons.calendar_today_rounded,
                                        size: 18,
                                        color: AppColors.lime,
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: const BorderSide(
                                          color: AppColors.darkCardBorder,
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: const BorderSide(
                                          color: AppColors.lime,
                                          width: 1.6,
                                        ),
                                      ),
                                    ),
                                    items: <DropdownMenuItem<int>>[
                                      for (
                                        int day =
                                            FixedBillPresets.minDueDayOfMonth;
                                        day <=
                                            FixedBillPresets.maxDueDayOfMonth;
                                        day++
                                      )
                                        DropdownMenuItem<int>(
                                          value: day,
                                          child: Text(
                                            'Day $day of every month',
                                          ),
                                        ),
                                    ],
                                    onChanged: (int? value) {
                                      if (value != null) {
                                        setState(() => _selectedDueDay = value);
                                      }
                                    },
                                  ),
                                  const SizedBox(height: 18),

                                  // 5. Category & Icon
                                  Text(
                                    'Category & Icon',
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 12,
                                    children: [
                                      for (final FixedBillCategoryPreset option
                                          in FixedBillPresets.options)
                                        _FixedBillCategoryTile(
                                          option: option,
                                          isSelected:
                                              option.id == _selectedCategory.id,
                                          onTap: () => setState(
                                            () => _selectedCategory = option,
                                          ),
                                        ),
                                    ],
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

                          // 6. Primary CTA: Add Fixed Bill
                          FilledButton(
                            key: const ValueKey<String>(
                              'submit_add_fixed_bill_button',
                            ),
                            onPressed: _handleSubmit,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.lime,
                              foregroundColor: AppColors.onLime,
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: Text(
                              'Add Fixed Bill',
                              style: textTheme.titleMedium?.copyWith(
                                color: AppColors.onLime,
                                fontWeight: FontWeight.w800,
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

class _FixedBillCategoryTile extends StatelessWidget {
  const _FixedBillCategoryTile({
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  final FixedBillCategoryPreset option;
  final bool isSelected;
  final VoidCallback onTap;

  static const double _tileWidth = 54;
  static const double _tileHeight = 50;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color badgeColor = parseCategoryHexColor(option.badgeBackgroundHex);
    final Color iconColor = parseCategoryHexColor(option.iconColorHex);

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${option.label} category',
      child: InkWell(
        key: ValueKey<String>('add_fixed_bill_category_${option.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: _tileWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: _tileWidth,
                height: _tileHeight,
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.lime
                        : AppColors.darkCardBorder,
                    width: isSelected ? 2.0 : 1.0,
                  ),
                ),
                child: Icon(
                  categoryIconFromName(option.iconName),
                  color: iconColor,
                  size: 24,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                option.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: textTheme.labelSmall?.copyWith(
                  color: isSelected
                      ? AppColors.lime
                      : colorScheme.onSurfaceVariant,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
