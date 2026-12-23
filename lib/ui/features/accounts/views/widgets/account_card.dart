import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.account, this.onTap});

  final Account account;
  final VoidCallback? onTap;

  String? _compactSubtitle() {
    if (account.isPrimary) {
      return 'Primary';
    }
    final String raw = account.subtitle?.trim() ?? '';
    if (raw.isEmpty) {
      return account.type == AccountType.cash ? 'Cash' : 'Bank';
    }
    final RegExp parenMatch = RegExp(r'\(([^)]+)\)');
    final RegExpMatch? match = parenMatch.firstMatch(raw);
    if (match != null) {
      final String inside = match.group(1)!.trim();
      if (inside.isNotEmpty) {
        return inside.split(RegExp(r'\s+')).first;
      }
    }
    final RegExp digitsMatch = RegExp(r'\d{4,}');
    final RegExpMatch? numMatch = digitsMatch.firstMatch(raw);
    if (numMatch != null) {
      final String digits = numMatch.group(0)!;
      final String last4 = digits.substring(digits.length - 4);
      return '•••• $last4';
    }
    final String firstWord = raw.split(RegExp(r'[\s•·]+')).first.trim();
    return firstWord.isEmpty ? null : firstWord;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String? shortSubtitle = _compactSubtitle();

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        child: Row(
          children: [
            _SolidIconBadge(account: account),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    account.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                  if (shortSubtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      shortSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  account.currency.code,
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  MoneyFormatter.formatNumber(account.balance),
                  style: textTheme.titleMedium?.copyWith(
                    color: account.balance < 0
                        ? colorScheme.error
                        : colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
            ),
          ],
        ),
      ),
    );
  }
}

class _SolidIconBadge extends StatelessWidget {
  const _SolidIconBadge({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final bool isCash = account.type == AccountType.cash;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: account.color,
        shape: AppShapes.squircle(12),
      ),
      child: SizedBox(
        width: 42,
        height: 42,
        child: Icon(
          isCash
              ? Icons.account_balance_wallet_outlined
              : Icons.account_balance_rounded,
          color: Colors.white,
          size: 21,
        ),
      ),
    );
  }
}
