import 'package:material_ui/material_ui.dart';

/// Frosted subpage header bar matching NewUI navigation chrome.
class FrostedSubpageTopBar extends StatelessWidget {
  /// Creates a [FrostedSubpageTopBar].
  const FrostedSubpageTopBar({
    super.key,
    required this.title,
    this.onBackPressed,
    this.trailing,
  });

  /// Centered header title.
  final String title;

  /// Optional custom back callback; defaults to [NavigatorState.maybePop].
  final VoidCallback? onBackPressed;

  /// Optional trailing action widget; defaults to a 40px spacer to keep
  /// [title] centered.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Material(
          color: Colors.white.withValues(alpha: 0.07),
          shape: CircleBorder(
            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onBackPressed ?? () => Navigator.of(context).maybePop(),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                Icons.chevron_left_rounded,
                color: colorScheme.onSurface,
                size: 24,
              ),
            ),
          ),
        ),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
        ),
        trailing ?? const SizedBox(width: 40),
      ],
    );
  }
}
