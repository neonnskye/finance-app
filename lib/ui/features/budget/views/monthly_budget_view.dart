import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/monthly_budget_summary.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../../core/widgets/frosted_subpage_top_bar.dart';
import '../../../core/widgets/section_label.dart';
import '../../../core/widgets/squircle_inset_card.dart';
import '../view_models/monthly_budget_view_model.dart';
import 'widgets/budget_category_progress_card.dart';
import 'widgets/budget_month_selector.dart';
import 'widgets/monthly_budget_overview_card.dart';

/// Main Monthly Budget screen displaying the selected month's income,
/// assigned budget, used/available/unassigned summary, and per-category
/// progress cards.
class MonthlyBudgetView extends StatelessWidget {
  /// Creates a [MonthlyBudgetView].
  const MonthlyBudgetView({
    super.key,
    required this.viewModel,
    this.onOpenProfile,
  });

  /// ViewModel supplying selected month, loading/error states, and computed
  /// [MonthlyBudgetSummary].
  final MonthlyBudgetViewModel viewModel;

  /// Optional callback invoked when the user taps the Profile tab.
  final VoidCallback? onOpenProfile;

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
            onOpenProfile?.call();
          }
        },
      ),
      body: Stack(
        children: [
          const AtmosphericLimeGlow(height: 260, alpha: 0.24),
          SafeArea(
            child: ListenableBuilder(
              listenable: viewModel,
              builder: (BuildContext context, Widget? child) {
                final MonthlyBudgetSummary summary = viewModel.summary;

                return CustomScrollView(
                  slivers: [
                    const SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        12,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: FrostedSubpageTopBar(title: 'Monthly Budget'),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.xs,
                        AppSpacing.md,
                        AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: BudgetMonthSelector(
                          selectedMonth: viewModel.selectedMonth,
                          onPreviousMonth: viewModel.selectPreviousMonth,
                          onNextMonth: viewModel.selectNextMonth,
                        ),
                      ),
                    ),
                    if (viewModel.isLoading)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (viewModel.hasError)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: _BudgetErrorCard(
                            message:
                                viewModel.errorMessage ??
                                'Failed to load monthly budget data.',
                            onRetry: viewModel.loadBudget,
                          ),
                        ),
                      )
                    else ...[
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          20,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: MonthlyBudgetOverviewCard(summary: summary),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          10,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: SectionLabel(
                            title:
                                'CATEGORY PROGRESS (${summary.categories.length} '
                                '${summary.categories.length == 1 ? 'CATEGORY' : 'CATEGORIES'})',
                          ),
                        ),
                      ),
                      if (summary.categories.isEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: _BudgetEmptyCategoriesCard(
                              colorScheme: colorScheme,
                              textTheme: textTheme,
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
                          sliver: SliverList.separated(
                            itemCount: summary.categories.length,
                            separatorBuilder: (
                              BuildContext context,
                              int index,
                            ) => const SizedBox(height: 12),
                            itemBuilder: (BuildContext context, int index) {
                              return BudgetCategoryProgressCard(
                                item: summary.categories[index],
                                currency: summary.currency,
                              );
                            },
                          ),
                        ),
                    ],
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

class _BudgetErrorCard extends StatelessWidget {
  const _BudgetErrorCard({required this.message, required this.onRetry});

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

class _BudgetEmptyCategoriesCard extends StatelessWidget {
  const _BudgetEmptyCategoriesCard({
    required this.colorScheme,
    required this.textTheme,
  });

  final ColorScheme colorScheme;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return SquircleInsetCard(
      radius: 18,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.pie_chart_outline_rounded,
              size: 32,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'No budget categories yet',
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Expense categories will appear here once configured.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
