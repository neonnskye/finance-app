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
import 'widgets/budget_amount_input_row.dart';
import 'widgets/budget_category_setup_row.dart';
import 'widgets/budget_dashed_action_button.dart';
import 'widgets/budget_month_selector.dart';

/// Main entry screen when tapping the Budget navigation tab.
///
/// Combines Dhare's established dark NewUI design system with a clean,
/// scannable budgeting hierarchy: month selector, unified Remaining-to-Allocate
/// and Monthly Income overview card, tappable Variable Expense Budgets rows
/// (navigating to [EditBudgetCategoryView]), clearly separated Fixed Monthly
/// Bills, and primary `View Budget Progress` navigation.
class BudgetSetupView extends StatefulWidget {
  /// Creates a [BudgetSetupView].
  const BudgetSetupView({
    super.key,
    required this.viewModel,
    required this.onViewBudgetProgress,
    this.onAddBudgetCategory,
    this.onEditBudgetCategory,
    this.onAddFixedBill,
    this.onOpenProfile,
  });

  /// Shared budget ViewModel keeping setup caps and progress view synchronized.
  final MonthlyBudgetViewModel viewModel;

  /// Navigates to the Budget Progress screen (`MonthlyBudgetView`).
  final VoidCallback onViewBudgetProgress;

  /// Optional entry point for creating a new variable budget category (`02A`).
  final VoidCallback? onAddBudgetCategory;

  /// Optional callback invoked when tapping an existing variable budget
  /// category row to open `EditBudgetCategoryView` (`02B`).
  final ValueChanged<CategoryBudgetProgress>? onEditBudgetCategory;

  /// Optional entry point for adding a new fixed monthly bill.
  final VoidCallback? onAddFixedBill;

  /// Optional callback when tapping the Profile bottom navigation tab.
  final VoidCallback? onOpenProfile;

  @override
  State<BudgetSetupView> createState() => _BudgetSetupViewState();
}

class _BudgetSetupViewState extends State<BudgetSetupView> {
  late final TextEditingController _incomeController;
  late final FocusNode _incomeFocusNode;
  late String _lastMonthKey;
  String? _incomeError;

  @override
  void initState() {
    super.initState();
    _lastMonthKey = widget.viewModel.selectedMonthKey;
    _incomeController = TextEditingController(text: _formatIncome());
    _incomeFocusNode = FocusNode();
    widget.viewModel.addListener(_syncIncomeIfUnfocused);
  }

  @override
  void didUpdateWidget(covariant BudgetSetupView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewModel != widget.viewModel) {
      oldWidget.viewModel.removeListener(_syncIncomeIfUnfocused);
      widget.viewModel.addListener(_syncIncomeIfUnfocused);
      _syncIncomeIfUnfocused();
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_syncIncomeIfUnfocused);
    _incomeController.dispose();
    _incomeFocusNode.dispose();
    super.dispose();
  }

  String _formatIncome() {
    return MoneyFormatter.formatMinorNumber(
      widget.viewModel.effectiveMonthlyIncomeMinor,
      widget.viewModel.currency,
    );
  }

  void _syncIncomeIfUnfocused() {
    if (!mounted) {
      return;
    }
    final String currentMonthKey = widget.viewModel.selectedMonthKey;
    final bool monthChanged = currentMonthKey != _lastMonthKey;
    if (monthChanged) {
      _lastMonthKey = currentMonthKey;
      if (_incomeFocusNode.hasFocus) {
        _incomeFocusNode.unfocus();
      }
      if (_incomeError != null) {
        setState(() => _incomeError = null);
      }
      final String formatted = _formatIncome();
      if (_incomeController.text != formatted) {
        _incomeController.text = formatted;
      }
      return;
    }
    if (_incomeFocusNode.hasFocus) {
      return;
    }
    final String formatted = _formatIncome();
    if (_incomeController.text != formatted) {
      _incomeController.text = formatted;
    }
  }

  void _handleIncomeChanged(String raw) {
    final String? error = widget.viewModel.updatePlannedMonthlyIncomeFromText(
      raw,
    );
    if (error != _incomeError) {
      setState(() => _incomeError = error);
    }
  }

  void _showMilestonePlaceholder(String featureName) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '$featureName will be available in the next milestone.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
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
                final MonthlyBudgetSummary summary = vm.summary;
                final int remainingMinor = vm.remainingToAllocateMinor;
                final ZeroBasedBudgetState budgetState =
                    vm.zeroBasedBudgetState;
                final bool isOverAllocated =
                    budgetState == ZeroBasedBudgetState.overAllocated;
                final String remainingLabel = isOverAllocated
                    ? '-${MoneyFormatter.formatWithCodeMinor(remainingMinor.abs(), vm.currency)}'
                    : MoneyFormatter.formatWithCodeMinor(
                        remainingMinor,
                        vm.currency,
                      );
                final String variableTotalLabel =
                    MoneyFormatter.formatWithCodeMinor(
                      summary.variableAssignedMinor,
                      vm.currency,
                    );
                final String fixedTotalLabel =
                    MoneyFormatter.formatWithCodeMinor(
                      summary.fixedBillsMinor,
                      vm.currency,
                    );
                final int totalAllocatedMinor = summary.totalAssignedMinor;
                final double allocationRatio =
                    vm.effectiveMonthlyIncomeMinor <= 0
                    ? 0.0
                    : (totalAllocatedMinor / vm.effectiveMonthlyIncomeMinor)
                          .clamp(0.0, 1.0);

                return CustomScrollView(
                  slivers: [
                    // 1. Consistent NewUI Top Bar
                    const SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        12,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: FrostedSubpageTopBar(title: 'Budget Setup'),
                      ),
                    ),

                    // 2. Month Selector
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        0,
                        AppSpacing.md,
                        AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: BudgetMonthSelector(
                          selectedMonth: vm.selectedMonth,
                          onPreviousMonth: vm.selectPreviousMonth,
                          onNextMonth: vm.selectNextMonth,
                        ),
                      ),
                    ),

                    if (vm.isLoading)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (vm.hasError)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: _BudgetSetupErrorCard(
                            message:
                                vm.errorMessage ??
                                'Failed to load monthly budget data.',
                            onRetry: vm.loadBudget,
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          AppSpacing.xl,
                        ),
                        sliver: SliverList.list(
                          children: [
                            if (vm.persistenceErrorMessage != null) ...[
                              _BudgetPersistenceErrorBanner(
                                message: vm.persistenceErrorMessage!,
                                onRetry: vm.loadBudget,
                              ),
                              const SizedBox(height: AppSpacing.md),
                            ],
                            // 3. Unified Overview Card: Remaining to Allocate + Compact Monthly Income
                            _BudgetOverviewCard(
                              currencyCode: vm.currency.code,
                              decimalDigits: vm.currency.decimalDigits,
                              remainingLabel: remainingLabel,
                              budgetState: budgetState,
                              allocationRatio: allocationRatio,
                              variableTotalLabel: variableTotalLabel,
                              fixedTotalLabel: fixedTotalLabel,
                              incomeController: _incomeController,
                              incomeFocusNode: _incomeFocusNode,
                              incomeError: _incomeError,
                              onIncomeChanged: _handleIncomeChanged,
                            ),
                            const SizedBox(height: AppSpacing.lg),

                            // 4. Variable Expense Budgets Section (tap row to edit)
                            _BudgetSectionHeader(
                              title: 'Variable Expense Budgets',
                              trailingLabel: 'Total: $variableTotalLabel',
                              trailingColor: AppColors.lime,
                              trailingBold: true,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            SquircleInsetCard(
                              radius: 20,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (vm.variableExpenseBudgets.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        AppSpacing.md,
                                        AppSpacing.md,
                                        AppSpacing.md,
                                        4,
                                      ),
                                      child: Text(
                                        'No variable budget categories yet.',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  for (
                                    int i = 0;
                                    i < vm.variableExpenseBudgets.length;
                                    i++
                                  ) ...[
                                    BudgetCategorySetupRow(
                                      key: ValueKey<String>(
                                        'var_cat_${vm.variableExpenseBudgets[i].category.id}',
                                      ),
                                      item: vm.variableExpenseBudgets[i],
                                      currency: vm.currency,
                                      onTap: () {
                                        final CategoryBudgetProgress item =
                                            vm.variableExpenseBudgets[i];
                                        if (widget.onEditBudgetCategory !=
                                            null) {
                                          widget.onEditBudgetCategory!(item);
                                        } else {
                                          _showMilestonePlaceholder(
                                            'Edit Budget Category',
                                          );
                                        }
                                      },
                                    ),
                                    if (i <
                                        vm.variableExpenseBudgets.length - 1)
                                      Divider(
                                        height: 1,
                                        indent: AppSpacing.md,
                                        endIndent: AppSpacing.md,
                                        color: Colors.white.withValues(
                                          alpha: 0.07,
                                        ),
                                      ),
                                  ],
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      AppSpacing.md,
                                      10,
                                      AppSpacing.md,
                                      AppSpacing.md,
                                    ),
                                    child: BudgetDashedActionButton(
                                      label: '+ Add New Budget Category',
                                      onTap: () {
                                        if (!vm.hasValidMonthlyIncome) {
                                          setState(() {
                                            _incomeError = MonthlyBudgetViewModel
                                                .missingMonthlyIncomeMessage;
                                          });
                                          _incomeFocusNode.requestFocus();
                                          ScaffoldMessenger.of(context)
                                            ..hideCurrentSnackBar()
                                            ..showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  MonthlyBudgetViewModel
                                                      .missingMonthlyIncomeMessage,
                                                ),
                                              ),
                                            );
                                          return;
                                        }
                                        final VoidCallback? onAdd =
                                            widget.onAddBudgetCategory;
                                        if (onAdd != null) {
                                          onAdd();
                                        } else {
                                          _showMilestonePlaceholder(
                                            'Create Budget Category',
                                          );
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),

                            // 5. Fixed Monthly Bills Section
                            _BudgetSectionHeader(
                              title: 'Fixed Monthly Bills',
                              trailingLabel: 'Total: $fixedTotalLabel',
                              trailingColor: AppColors.lime,
                              trailingBold: true,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            SquircleInsetCard(
                              radius: 20,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (vm.fixedBills.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        AppSpacing.md,
                                        AppSpacing.md,
                                        AppSpacing.md,
                                        4,
                                      ),
                                      child: Text(
                                        'No fixed monthly bills added for this month yet.',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  for (
                                    int i = 0;
                                    i < vm.fixedBills.length;
                                    i++
                                  ) ...[
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.md,
                                        vertical: 12,
                                      ),
                                      child: BudgetAmountInputRow(
                                        key: ValueKey<String>(
                                          'fixed_bill_${vm.fixedBills[i].id}',
                                        ),
                                        icon: categoryIconFromName(
                                          vm.fixedBills[i].iconName,
                                        ),
                                        badgeBackground: parseCategoryHexColor(
                                          vm.fixedBills[i].badgeBackgroundHex,
                                        ),
                                        iconColor: parseCategoryHexColor(
                                          vm.fixedBills[i].iconColorHex,
                                        ),
                                        title: vm.fixedBills[i].name,
                                        amountMinor:
                                            vm.fixedBills[i].amountMinor,
                                        currency: vm.currency,
                                        onAmountSubmitted: (String raw) =>
                                            vm.updateFixedBillAmountFromText(
                                              vm.fixedBills[i].id,
                                              raw,
                                            ),
                                      ),
                                    ),
                                    if (i < vm.fixedBills.length - 1)
                                      Divider(
                                        height: 1,
                                        indent: AppSpacing.md,
                                        endIndent: AppSpacing.md,
                                        color: Colors.white.withValues(
                                          alpha: 0.07,
                                        ),
                                      ),
                                  ],
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      AppSpacing.md,
                                      8,
                                      AppSpacing.md,
                                      AppSpacing.md,
                                    ),
                                    child: BudgetDashedActionButton(
                                      label: '+ Add New Fixed Bill',
                                      onTap:
                                          widget.onAddFixedBill ??
                                          () => _showMilestonePlaceholder(
                                            'Add Fixed Bill',
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),

                            // 6. Primary CTA: View Budget Progress
                            FilledButton(
                              onPressed: widget.onViewBudgetProgress,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.lime,
                                foregroundColor: AppColors.onLime,
                                minimumSize: const Size.fromHeight(54),
                                shape: const StadiumBorder(),
                              ),
                              child: Text(
                                'View Budget Progress',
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

class _BudgetSetupErrorCard extends StatelessWidget {
  const _BudgetSetupErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return SquircleInsetCard(
      radius: 18,
      color: AppColors.darkError.withValues(alpha: 0.12),
      borderColor: AppColors.darkError.withValues(alpha: 0.55),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.darkError),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.darkError,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton.tonal(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.darkError.withValues(alpha: 0.18),
                foregroundColor: AppColors.darkError,
                minimumSize: const Size(0, AppSizes.tapTarget),
                shape: AppShapes.squircle(12),
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetPersistenceErrorBanner extends StatelessWidget {
  const _BudgetPersistenceErrorBanner({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return SquircleInsetCard(
      radius: 14,
      color: AppColors.darkError.withValues(alpha: 0.12),
      borderColor: AppColors.darkError.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: AppColors.darkError,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.darkError,
                ),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Reload')),
          ],
        ),
      ),
    );
  }
}

class _BudgetSectionHeader extends StatelessWidget {
  const _BudgetSectionHeader({
    required this.title,
    this.trailingLabel,
    this.trailingColor,
    this.trailingBold = false,
  });

  final String title;
  final String? trailingLabel;
  final Color? trailingColor;
  final bool trailingBold;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (trailingLabel != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(
              trailingLabel!,
              style: (trailingBold ? textTheme.labelLarge : textTheme.bodySmall)
                  ?.copyWith(
                    color: trailingColor ?? colorScheme.onSurfaceVariant,
                    fontWeight: trailingBold
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BudgetOverviewCard extends StatelessWidget {
  const _BudgetOverviewCard({
    required this.currencyCode,
    required this.decimalDigits,
    required this.remainingLabel,
    required this.budgetState,
    required this.allocationRatio,
    required this.variableTotalLabel,
    required this.fixedTotalLabel,
    required this.incomeController,
    required this.incomeFocusNode,
    required this.incomeError,
    required this.onIncomeChanged,
  });

  final String currencyCode;
  final int decimalDigits;
  final String remainingLabel;
  final ZeroBasedBudgetState budgetState;
  final double allocationRatio;
  final String variableTotalLabel;
  final String fixedTotalLabel;
  final TextEditingController incomeController;
  final FocusNode incomeFocusNode;
  final String? incomeError;
  final ValueChanged<String> onIncomeChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool hasIncomeError = incomeError != null;
    final bool isOverAllocated =
        budgetState == ZeroBasedBudgetState.overAllocated;
    final String statusBadgeLabel = switch (budgetState) {
      ZeroBasedBudgetState.needsIncome => 'Set income',
      ZeroBasedBudgetState.underAllocated => 'On track',
      ZeroBasedBudgetState.balanced => 'Balanced',
      ZeroBasedBudgetState.overAllocated => 'Over allocated',
    };
    final Color statusAccentColor = switch (budgetState) {
      ZeroBasedBudgetState.needsIncome => const Color(0xFFFBBF24),
      ZeroBasedBudgetState.underAllocated => AppColors.lime,
      ZeroBasedBudgetState.balanced => AppColors.lime,
      ZeroBasedBudgetState.overAllocated => AppColors.darkError,
    };

    return SquircleInsetCard(
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Prominent Remaining to Allocate hero block
          ColoredBox(
            color: isOverAllocated
                ? AppColors.darkError.withValues(alpha: 0.12)
                : AppColors.heroTileSurface,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                16,
                AppSpacing.md,
                14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Remaining to Allocate:',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: isOverAllocated
                                ? AppColors.darkError
                                : AppColors.lime,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: statusAccentColor.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          statusBadgeLabel,
                          style: textTheme.labelSmall?.copyWith(
                            color: statusAccentColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    remainingLabel,
                    style: textTheme.headlineMedium?.copyWith(
                      color: isOverAllocated
                          ? AppColors.darkError
                          : colorScheme.onSurface,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: allocationRatio,
                      minHeight: 5,
                      backgroundColor: Colors.white.withValues(alpha: 0.1),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        isOverAllocated ? AppColors.darkError : AppColors.lime,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Variable: $variableTotalLabel',
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Fixed: $fixedTotalLabel',
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),

          // Compact Monthly Income row
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Monthly Income',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Container(
                      width: 164,
                      decoration: BoxDecoration(
                        color: AppColors.darkSurfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: hasIncomeError
                              ? AppColors.darkError
                              : AppColors.lime,
                          width: 1.4,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      child: Row(
                        children: [
                          Text(
                            currencyCode,
                            style: textTheme.labelMedium?.copyWith(
                              color: AppColors.lime,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              key: const ValueKey<String>(
                                'monthly_income_input',
                              ),
                              controller: incomeController,
                              focusNode: incomeFocusNode,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: false,
                                  ),
                              inputFormatters: [
                                ThousandsSeparatorInputFormatter(
                                  maxDecimalDigits: decimalDigits,
                                  allowNegative: false,
                                  allowInvalidPassthrough: true,
                                ),
                              ],
                              textAlign: TextAlign.end,
                              onChanged: onIncomeChanged,
                              style: textTheme.titleSmall?.copyWith(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w800,
                              ),
                              decoration: const InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 9,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (hasIncomeError) ...[
                  const SizedBox(height: 6),
                  Text(
                    incomeError!,
                    textAlign: TextAlign.end,
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.darkError,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
