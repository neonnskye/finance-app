import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../domain/services/sms_transaction_validator.dart';

/// Displays validation status, errors, warnings, and whether the parsed
/// transaction can proceed to the upcoming review stage.
class ValidationFeedbackCard extends StatelessWidget {
  const ValidationFeedbackCard({
    super.key,
    required this.validationResult,
    this.onProceedPressed,
    this.showActionButton = true,
    this.actionLabel,
  });

  final SmsValidationResult validationResult;
  final VoidCallback? onProceedPressed;
  final bool showActionButton;
  final String? actionLabel;

  static const Color _warningAmber = Color(0xFFF59E0B);

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool canProceed = validationResult.canProceedToReview;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(
          color: canProceed
              ? colorScheme.primary.withValues(alpha: 0.5)
              : colorScheme.error.withValues(alpha: 0.7),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  canProceed ? Icons.verified_outlined : Icons.gpp_bad_outlined,
                  color: canProceed ? colorScheme.primary : colorScheme.error,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    canProceed
                        ? 'Ready for Review Stage'
                        : 'Validation Blocked',
                    style: textTheme.titleMedium?.copyWith(
                      color: canProceed
                          ? colorScheme.primary
                          : colorScheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              canProceed
                  ? 'Required fields passed validation. Review any warnings '
                        'before confirming.'
                  : 'Resolve all validation errors before confirming this '
                        'transaction.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (validationResult.errors.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              _IssueSection(
                title: 'Errors (${validationResult.errors.length})',
                items: validationResult.errors,
                accentColor: colorScheme.error,
                icon: Icons.error_outline_rounded,
              ),
            ],
            if (validationResult.warnings.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              _IssueSection(
                title: 'Warnings (${validationResult.warnings.length})',
                items: validationResult.warnings,
                accentColor: _warningAmber,
                icon: Icons.warning_amber_rounded,
              ),
            ],
            if (showActionButton) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                onPressed: onProceedPressed,
                icon: const Icon(Icons.rate_review_outlined, size: 18),
                label: Text(
                  actionLabel ??
                      (canProceed ? 'Review & Edit' : 'Review & Fix Errors'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _IssueSection extends StatelessWidget {
  const _IssueSection({
    required this.title,
    required this.items,
    required this.accentColor,
    required this.icon,
  });

  final String title;
  final List<String> items;
  final Color accentColor;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        border: Border.all(color: accentColor.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: textTheme.labelLarge?.copyWith(
                color: accentColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            for (final String message in items)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 16, color: accentColor),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        message,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
