import 'package:material_ui/material_ui.dart';

/// Centered 40x4 drag handle pill displayed at the top of modal bottom sheets.
class SheetDragHandle extends StatelessWidget {
  /// Creates a [SheetDragHandle].
  const SheetDragHandle({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.outlineVariant,
          borderRadius: const BorderRadius.all(Radius.circular(999)),
        ),
        child: const SizedBox(width: 40, height: 4),
      ),
    );
  }
}
