import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/budget_template.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/currency.dart';
import '../../../core/formatters/money_formatter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../../core/widgets/frosted_subpage_top_bar.dart';
import '../../../core/widgets/section_label.dart';
import '../../../core/widgets/squircle_inset_card.dart';
import '../view_models/monthly_budget_view_model.dart';

/// Budget Template Preview screen matching Figma `07A` (Essential),
/// `07B` (Student), `07C` (Family), and `07D` (Custom) in Dhare's dark NewUI.
class BudgetTemplatePreviewView extends StatefulWidget {
  /// Creates a [BudgetTemplatePreviewView].
  const BudgetTemplatePreviewView({
    super.key,
    required this.template,
    required this.viewModel,
    this.selectedNavTab = AppNavTab.profile,
    this.onOpenBudget,
    this.onOpenProfile,
  });

  /// Selected budget template being previewed.
  final BudgetTemplate template;

  /// Shared budget ViewModel used for currency and template application.
  final MonthlyBudgetViewModel viewModel;

  /// Active bottom navigation section preserved from the calling screen.
  final AppNavTab selectedNavTab;

  /// Optional callback when tapping the Budget bottom navigation tab.
  final VoidCallback? onOpenBudget;

  /// Optional callback when tapping the Profile bottom navigation tab.
  final VoidCallback? onOpenProfile;

  @override
  State<BudgetTemplatePreviewView> createState() =>
      _BudgetTemplatePreviewViewState();
}

class _BudgetTemplatePreviewViewState extends State<BudgetTemplatePreviewView> {
  static const double _progressBarHeight = 5;
  static const Color _summaryBarFill = Color(0xFF17260D);

  bool _isApplying = false;
  String? _applyError;

  Future<void> _handleApplyTemplate() async {
    if (_isApplying) {
      return;
    }

    final BudgetTemplate template = widget.template;
    final String zeroAmountLabel = MoneyFormatter.formatWithCodeMinor(
      0,
      widget.viewModel.currency,
    );
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: Text('Apply ${template.name}?'),
          content: Text(
            template.isCustom
                ? 'Your existing categories, allocations, and fixed bills '
                      'will remain unchanged so you can add custom categories '
                      'in Budget Setup.'
                : 'Applying "${template.name}" will add its categories to your '
                      'budget starting at $zeroAmountLabel so you can assign '
                      'amounts later. Your existing categories, allocations, '
                      'and fixed bills will remain unchanged.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey<String>('confirm_apply_template_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.lime,
                foregroundColor: AppColors.onLime,
              ),
              child: const Text('Apply Template'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    setState(() {
      _isApplying = true;
      _applyError = null;
    });

    final String? error = await widget.viewModel.applyBudgetTemplate(template);
    if (!mounted) {
      return;
    }

    if (error != null) {
      setState(() {
        _isApplying = false;
        _applyError = error;
      });
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Applied ${template.name}.')));
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final BudgetTemplate template = widget.template;
    final MonthlyBudgetViewModel vm = widget.viewModel;
    final Currency currency = vm.currency;

    // Illustrative example preview base (LKR 100,000); never applied as actual allocations.
    const int exampleBaseMinor = BudgetTemplates.defaultPreviewBaseMinor;
    final Map<String, int> allocations = template.allocateCategoriesMinor(
      exampleBaseMinor,
    );
    final int assignedTotalMinor = allocations.values.fold<int>(
      0,
      (int sum, int value) => sum + value,
    );
    final String availableLabel = MoneyFormatter.formatWithCodeMinor(
      exampleBaseMinor,
      currency,
    );
    final String assignedLabel = MoneyFormatter.formatWithCodeMinor(
      assignedTotalMinor,
      currency,
    );

    final Color accentColor = parseCategoryHexColor(template.accentColorHex);
    final Color badgeBg = parseCategoryHexColor(template.badgeBackgroundHex);

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: widget.selectedNavTab,
        onTabSelected: (AppNavTab tab) {
          if (tab == AppNavTab.overview) {
            Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
          } else if (tab == AppNavTab.budget &&
              widget.selectedNavTab != AppNavTab.budget) {
            widget.onOpenBudget?.call();
          } else if (tab == AppNavTab.profile) {
            widget.onOpenProfile?.call();
          }
        },
      ),
      body: Stack(
        children: [
          const AtmosphericLimeGlow(height: 260, alpha: 0.24),
          SafeArea(
            child: CustomScrollView(
              slivers: [
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    12,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: FrostedSubpageTopBar(title: 'Template Preview'),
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
                      // 1. Template Summary Card
                      SquircleInsetCard(
                        radius: 20,
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  DecoratedBox(
                                    decoration: ShapeDecoration(
                                      color: badgeBg,
                                      shape: AppShapes.squircle(
                                        12,
                                        side: BorderSide(
                                          color: accentColor.withValues(
                                            alpha: 0.45,
                                          ),
                                        ),
                                      ),
                                    ),
                                    child: SizedBox(
                                      width: 48,
                                      height: 48,
                                      child: Icon(
                                        template.icon,
                                        color: accentColor,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          template.previewTitle,
                                          style: textTheme.titleMedium
                                              ?.copyWith(
                                                color: colorScheme.onSurface,
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          template.previewDescription,
                                          style: textTheme.bodySmall?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: _summaryBarFill,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.lime.withValues(
                                      alpha: 0.28,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Available: $availableLabel',
                                        style: textTheme.labelLarge?.copyWith(
                                          color: AppColors.lime,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    if (!template.isCustom)
                                      Text(
                                        'Assigned: $assignedLabel',
                                        style: textTheme.labelLarge?.copyWith(
                                          color: colorScheme.onSurface,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // 2. Section Heading
                      SectionLabel(
                        title: template.isCustom
                            ? 'YOUR CATEGORIES (0 CATEGORIES)'
                            : 'EXAMPLE ALLOCATIONS (${template.categories.length} CATEGORIES)',
                      ),
                      const SizedBox(height: 10),

                      // 3. Category List or Custom Empty Canvas (07D)
                      if (template.isCustom)
                        SquircleInsetCard(
                          radius: 20,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: 40,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                DecoratedBox(
                                  decoration: ShapeDecoration(
                                    color: AppColors.darkSurfaceElevated,
                                    shape: AppShapes.squircle(
                                      14,
                                      side: const BorderSide(
                                        color: AppColors.darkCardBorder,
                                      ),
                                    ),
                                  ),
                                  child: const SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: Icon(
                                      Icons.add_rounded,
                                      color: AppColors.lime,
                                      size: 26,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No categories yet',
                                  style: textTheme.titleMedium?.copyWith(
                                    color: colorScheme.onSurface,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Add your own categories and set your own '
                                  'limits.',
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        for (final BudgetTemplateCategory category
                            in template.categories) ...[
                          _TemplateCategoryPreviewCard(
                            category: category,
                            amountFormatted: MoneyFormatter.formatWithCodeMinor(
                              allocations[category.id] ?? 0,
                              currency,
                            ),
                            progressBarHeight: _progressBarHeight,
                          ),
                          const SizedBox(height: 10),
                        ],

                      if (_applyError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _applyError!,
                          textAlign: TextAlign.center,
                          style: textTheme.labelMedium?.copyWith(
                            color: AppColors.darkError,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],

                      const SizedBox(height: 18),

                      // 4. Primary CTA: Use This Template / Start Custom Budget
                      FilledButton(
                        key: const ValueKey<String>('apply_template_button'),
                        onPressed: _isApplying ? null : _handleApplyTemplate,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.lime,
                          foregroundColor: AppColors.onLime,
                          minimumSize: const Size.fromHeight(54),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: _isApplying
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: AppColors.onLime,
                                ),
                              )
                            : Text(
                                template.primaryActionLabel,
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
            ),
          ),
        ],
      ),
    );
  }
}

class _TemplateCategoryPreviewCard extends StatelessWidget {
  const _TemplateCategoryPreviewCard({
    required this.category,
    required this.amountFormatted,
    required this.progressBarHeight,
  });

  final BudgetTemplateCategory category;
  final String amountFormatted;
  final double progressBarHeight;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color accentColor = parseCategoryHexColor(category.colorHex);
    final Color badgeBg = parseCategoryHexColor(category.badgeBackgroundHex);
    final Color iconColor = parseCategoryHexColor(category.iconColorHex);

    return SquircleInsetCard(
      radius: 16,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: badgeBg,
                    shape: AppShapes.squircle(
                      10,
                      side: BorderSide(
                        color: accentColor.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: Icon(
                      categoryIconFromName(category.iconName),
                      color: iconColor,
                      size: 19,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${category.percentage}% of budget',
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  amountFormatted,
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              child: LinearProgressIndicator(
                value: category.percentage / 100.0,
                minHeight: progressBarHeight,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation<Color>(accentColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
