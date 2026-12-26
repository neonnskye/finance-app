import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/budget_template.dart';
import '../../../../domain/models/category.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../../core/widgets/frosted_subpage_top_bar.dart';
import '../../../core/widgets/squircle_inset_card.dart';
import '../view_models/monthly_budget_view_model.dart';
import 'budget_template_preview_view.dart';

/// Budget Template Selection screen matching Figma
/// `07 - Budget Template Selection` in Dhare's dark NewUI theme.
class BudgetTemplateSelectionView extends StatelessWidget {
  /// Creates a [BudgetTemplateSelectionView].
  const BudgetTemplateSelectionView({
    super.key,
    required this.viewModel,
    this.selectedNavTab = AppNavTab.profile,
    this.onOpenBudget,
    this.onOpenProfile,
  });

  /// Shared budget ViewModel used for preview currency and template application.
  final MonthlyBudgetViewModel viewModel;

  /// Active bottom navigation section preserved while browsing templates.
  final AppNavTab selectedNavTab;

  /// Optional callback when tapping the Budget bottom navigation tab.
  final VoidCallback? onOpenBudget;

  /// Optional callback when tapping the Profile bottom navigation tab.
  final VoidCallback? onOpenProfile;

  Future<void> _openPreview(
    BuildContext context,
    BudgetTemplate template,
  ) async {
    final bool? applied = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (BuildContext previewContext) => BudgetTemplatePreviewView(
          template: template,
          viewModel: viewModel,
          selectedNavTab: selectedNavTab,
          onOpenBudget: onOpenBudget,
          onOpenProfile: onOpenProfile,
        ),
      ),
    );

    if (applied == true && context.mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: selectedNavTab,
        onTabSelected: (AppNavTab tab) {
          if (tab == AppNavTab.overview) {
            Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
          } else if (tab == AppNavTab.budget &&
              selectedNavTab != AppNavTab.budget) {
            onOpenBudget?.call();
          } else if (tab == AppNavTab.profile) {
            onOpenProfile?.call();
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
                    child: FrostedSubpageTopBar(title: 'Budget Templates'),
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
                      for (final BudgetTemplate template
                          in BudgetTemplates.all) ...[
                        _BudgetTemplateOptionCard(
                          template: template,
                          onTap: () => _openPreview(context, template),
                        ),
                        const SizedBox(height: 12),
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

class _BudgetTemplateOptionCard extends StatelessWidget {
  const _BudgetTemplateOptionCard({
    required this.template,
    required this.onTap,
  });

  static const double _badgeSize = 46;

  final BudgetTemplate template;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color accentColor = parseCategoryHexColor(template.accentColorHex);
    final Color badgeBg = parseCategoryHexColor(template.badgeBackgroundHex);

    return Semantics(
      button: true,
      label: '${template.name}, ${template.description}',
      child: SquircleInsetCard(
        radius: 18,
        borderColor: AppColors.darkCardBorder,
        child: InkWell(
          key: ValueKey<String>('budget_template_card_${template.id.name}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: badgeBg,
                    shape: AppShapes.squircle(
                      12,
                      side: BorderSide(
                        color: accentColor.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                  child: SizedBox(
                    width: _badgeSize,
                    height: _badgeSize,
                    child: Icon(template.icon, color: accentColor, size: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        template.name,
                        style: textTheme.titleSmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        template.description,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.85,
                          ),
                          fontSize: 12,
                        ),
                      ),
                      if (template.focusSummary.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          template.focusSummary,
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurface.withValues(
                              alpha: 0.86,
                            ),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
