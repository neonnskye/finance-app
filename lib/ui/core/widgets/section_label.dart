import 'package:material_ui/material_ui.dart';

/// Tracked uppercase section header label used above grouped NewUI cards.
class SectionLabel extends StatelessWidget {
  /// Creates a [SectionLabel].
  const SectionLabel({super.key, required this.title});

  /// Section title text.
  final String title;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: textTheme.labelMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.9,
        ),
      ),
    );
  }
}
