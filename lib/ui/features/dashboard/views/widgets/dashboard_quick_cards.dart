import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

class DashboardQuickCards extends StatelessWidget {
  const DashboardQuickCards({
    super.key,
    required this.goalName,
    required this.goalCurrentLabel,
    required this.goalTargetLabel,
    required this.goalProgress,
    required this.onQuickAddTap,
    this.onScanTap,
  });

  final String goalName;
  final String goalCurrentLabel;
  final String goalTargetLabel;
  final double goalProgress;
  final VoidCallback onQuickAddTap;
  final VoidCallback? onScanTap;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _QuickAddTransactionCard(
              onTap: onQuickAddTap,
              onScanTap: onScanTap,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _TopBudgetGoalCard(
              goalName: goalName,
              currentLabel: goalCurrentLabel,
              targetLabel: goalTargetLabel,
              progress: goalProgress,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAddTransactionCard extends StatelessWidget {
  const _QuickAddTransactionCard({required this.onTap, this.onScanTap});

  final VoidCallback onTap;
  final VoidCallback? onScanTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(
        20,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
      ),
      clipBehavior: .antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const .all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: .start,
            children: [
              Row(
                mainAxisAlignment: .spaceBetween,
                crossAxisAlignment: .start,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colorScheme.primary,
                      shape: .circle,
                      boxShadow: [
                        BoxShadow(
                          color: colorScheme.primary.withValues(alpha: 0.30),
                          blurRadius: 14,
                        ),
                      ],
                    ),
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.add_rounded,
                        color: colorScheme.onPrimary,
                        size: 22,
                      ),
                    ),
                  ),
                  if (onScanTap != null) _ScanReceiptButton(onTap: onScanTap!),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Quick Add Transaction',
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '+ Tap to create',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanReceiptButton extends StatelessWidget {
  const _ScanReceiptButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Tooltip(
      message: 'Scan receipt',
      child: Material(
        color: Colors.white.withValues(alpha: 0.07),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        clipBehavior: .antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              Icons.camera_alt_outlined,
              color: colorScheme.onSurface,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBudgetGoalCard extends StatelessWidget {
  const _TopBudgetGoalCard({
    required this.goalName,
    required this.currentLabel,
    required this.targetLabel,
    required this.progress,
  });

  static const Color _goalAccent = Color(0xFFA855F7);

  final String goalName;
  final String currentLabel;
  final String targetLabel;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.surfaceContainerHigh,
        shape: AppShapes.squircle(
          20,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Top Budget Goal',
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              goalName,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$currentLabel ',
                      style: textTheme.titleSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    TextSpan(
                      text: targetLabel,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                valueColor: const AlwaysStoppedAnimation<Color>(_goalAccent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
