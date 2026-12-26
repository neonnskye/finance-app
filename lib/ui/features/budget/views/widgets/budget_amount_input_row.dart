import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/currency.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/formatters/thousands_separator_input_formatter.dart';
import '../../../../core/theme/app_theme.dart';

/// Reusable row with icon badge, title, optional spending summary/progress bar,
/// and an inline monetary cap input field for Dhare's Budget Setup screen.
class BudgetAmountInputRow extends StatefulWidget {
  /// Creates a [BudgetAmountInputRow].
  const BudgetAmountInputRow({
    super.key,
    required this.icon,
    required this.badgeBackground,
    required this.iconColor,
    required this.title,
    required this.amountMinor,
    required this.currency,
    required this.onAmountSubmitted,
    this.spentMinor,
    this.accentColor,
  });

  final IconData icon;
  final Color badgeBackground;
  final Color iconColor;
  final String title;
  final int amountMinor;
  final Currency currency;

  /// Optional spent amount in minor units for the selected month. When
  /// provided, renders a compact spending label and thin progress indicator
  /// beneath [title].
  final int? spentMinor;

  /// Optional category accent color used for the spending progress bar.
  final Color? accentColor;

  /// Invoked when the user edits the cap; returns `null` if valid or an error
  /// message if invalid.
  final String? Function(String raw) onAmountSubmitted;

  @override
  State<BudgetAmountInputRow> createState() => _BudgetAmountInputRowState();
}

class _BudgetAmountInputRowState extends State<BudgetAmountInputRow> {
  static const double _badgeSize = 38;
  static const double _inputWidth = 128;

  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formattedInitialValue());
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant BudgetAmountInputRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focusNode.hasFocus &&
        (oldWidget.amountMinor != widget.amountMinor ||
            oldWidget.currency != widget.currency)) {
      _controller.text = _formattedInitialValue();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _formattedInitialValue() {
    return MoneyFormatter.formatMinorNumber(
      widget.amountMinor,
      widget.currency,
    );
  }

  void _handleChanged(String value) {
    final String? error = widget.onAmountSubmitted(value);
    if (error != _validationError) {
      setState(() => _validationError = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isLight = colorScheme.brightness == Brightness.light;
    final bool hasError = _validationError != null;
    final Color errorColor = colorScheme.error;

    final int? spentMinor = widget.spentMinor;
    final bool hasSpendingInfo = spentMinor != null;
    final bool isOverBudget =
        hasSpendingInfo && spentMinor > widget.amountMinor;
    final double spendProgress = !hasSpendingInfo
        ? 0
        : (widget.amountMinor <= 0
              ? (spentMinor > 0 ? 1.0 : 0.0)
              : (spentMinor / widget.amountMinor).clamp(0.0, 1.0));

    final String? spendingLabel = !hasSpendingInfo
        ? null
        : isOverBudget
        ? 'Over by ${MoneyFormatter.formatWithCodeMinor(spentMinor - widget.amountMinor, widget.currency)}'
        : spentMinor == 0
        ? 'No spend yet'
        : 'Spent ${MoneyFormatter.formatWithCodeMinor(spentMinor, widget.currency)}';

    final Color progressColor = isOverBudget
        ? errorColor
        : (widget.accentColor ?? colorScheme.primary);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: widget.badgeBackground,
                shape: AppShapes.squircle(11),
              ),
              child: SizedBox(
                width: _badgeSize,
                height: _badgeSize,
                child: Icon(widget.icon, color: widget.iconColor, size: 19),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (spendingLabel != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      spendingLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: isOverBudget
                            ? errorColor
                            : colorScheme.onSurfaceVariant,
                        fontWeight: isOverBudget
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: spendProgress,
                        minHeight: 4,
                        backgroundColor: isLight
                            ? const Color(0xFFEFEEEA)
                            : Colors.white.withValues(alpha: 0.08),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          progressColor,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: _inputWidth,
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  ThousandsSeparatorInputFormatter(
                    maxDecimalDigits: widget.currency.decimalDigits,
                    allowNegative: false,
                    allowInvalidPassthrough: true,
                  ),
                ],
                textAlign: TextAlign.end,
                onChanged: _handleChanged,
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  prefixText: '${widget.currency.code} ',
                  prefixStyle: textTheme.labelMedium?.copyWith(
                    color: AppColors.lime,
                    fontWeight: FontWeight.w700,
                  ),
                  filled: true,
                  fillColor: isLight
                      ? const Color(0xFFF4F3EF)
                      : AppColors.darkSurfaceElevated,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 10,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: BorderSide(
                      color: hasError
                          ? errorColor
                          : isLight
                          ? const Color(0xFFE7E5DF)
                          : Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: BorderSide(
                      color: hasError ? errorColor : AppColors.lime,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (hasError) ...[
          const SizedBox(height: 4),
          Text(
            _validationError!,
            textAlign: TextAlign.end,
            style: textTheme.labelSmall?.copyWith(color: errorColor),
          ),
        ],
      ],
    );
  }
}
