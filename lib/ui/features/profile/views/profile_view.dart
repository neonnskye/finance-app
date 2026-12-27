import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../features/analytics/ui/views/app_settings_screen.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../accounts/view_models/accounts_view_model.dart';
import '../../accounts/views/accounts_view.dart';
import '../view_models/profile_view_model.dart';

class ProfileView extends StatelessWidget {
  const ProfileView({
    super.key,
    required this.profileViewModel,
    required this.accountsViewModel,
    this.onOpenTransactions,
    this.onOpenSmsSync,
    this.onOpenAnalytics,
    this.onOpenAppSettings,
    this.onSignOut,
  });

  final ProfileViewModel profileViewModel;
  final AccountsViewModel accountsViewModel;
  final VoidCallback? onOpenTransactions;
  final VoidCallback? onOpenSmsSync;
  final VoidCallback? onOpenAnalytics;
  final VoidCallback? onOpenAppSettings;
  final Future<void> Function()? onSignOut;

  Future<void> _openAppSettingsScreen(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext settingsContext) => AppSettingsScreen(
          onNavTabSelected: (AppNavTab tab) {
            if (tab == AppNavTab.overview) {
              Navigator.of(settingsContext)
                  .popUntil((Route<dynamic> r) => r.isFirst);
            } else if (tab == AppNavTab.budget) {
              Navigator.of(settingsContext).pop();
              _openAccountsScreen(context);
            } else if (tab == AppNavTab.analytics) {
              Navigator.of(settingsContext).pop();
              onOpenAnalytics?.call();
            } else if (tab == AppNavTab.profile) {
              Navigator.of(settingsContext).pop();
            }
          },
        ),
      ),
    );
  }

  Future<void> _openAccountsScreen(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => AccountsView(
          viewModel: accountsViewModel,
          onOpenAnalytics: onOpenAnalytics,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Listenable combined = Listenable.merge([
      profileViewModel,
      accountsViewModel,
    ]);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.profile,
        onTabSelected: (AppNavTab tab) {
          if (tab == AppNavTab.overview) {
            Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
          } else if (tab == AppNavTab.budget) {
            _openAccountsScreen(context);
          } else if (tab == AppNavTab.analytics) {
            onOpenAnalytics?.call();
          }
        },
      ),
      body: Stack(
        children: [
          const AtmosphericLimeGlow(height: 280, alpha: 0.24),
          SafeArea(
            child: ListenableBuilder(
              listenable: combined,
              builder: (BuildContext context, Widget? child) {
                final List<Account> bankAccounts =
                    accountsViewModel.bankAccounts;
                final String bankNames = bankAccounts.isEmpty
                    ? 'No bank accounts linked'
                    : bankAccounts.map((Account a) => a.name).join(', ');
                final int bankCount = bankAccounts.length;

                return CustomScrollView(
                  slivers: [
                    const SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        12,
                      ),
                      sliver: SliverToBoxAdapter(child: _ProfileHeader()),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        4,
                        AppSpacing.md,
                        20,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _FloatingUserIdentity(
                          name: profileViewModel.userName,
                          email: profileViewModel.userEmail,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        0,
                        AppSpacing.md,
                        20,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _ProfileStatsCard(
                          linkedBanksCount: '$bankCount',
                          budgetMode: profileViewModel.budgetMode,
                          cribScore: profileViewModel.cribScore,
                          cribRating: profileViewModel.cribRating,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _SettingsGroupCard(
                          children: [
                            _SettingsRow(
                              icon: Icons.account_balance_rounded,
                              iconBackground: const Color(0xFF2563EB),
                              iconColor: Colors.white,
                              title: 'Bank Accounts',
                              subtitle: bankNames,
                              onTap: () => _openAccountsScreen(context),
                            ),
                            _SettingsRow(
                              icon: Icons.sms_outlined,
                              iconBackground: Theme.of(context)
                                  .colorScheme
                                  .primary,
                              iconColor: Theme.of(context)
                                  .colorScheme
                                  .onPrimary,
                              title: 'Bank SMS Auto-Sync',
                              subtitle: profileViewModel.smsSyncSubtitle,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _StatusPill(
                                    label: profileViewModel.smsSyncStatusBadge,
                                    isActive: profileViewModel.isSmsSyncEnabled,
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant
                                        .withValues(alpha: 0.65),
                                    size: 18,
                                  ),
                                ],
                              ),
                              onTap:
                                  onOpenSmsSync ??
                                  (profileViewModel.hasSmsSyncCoordinator
                                      ? () =>
                                            profileViewModel.setSmsSyncEnabled(
                                              !profileViewModel
                                                  .isSmsSyncEnabled,
                                            )
                                      : () {}),
                            ),
                            _SettingsRow(
                              icon: Icons.currency_exchange_rounded,
                              iconBackground: const Color(0xFFEA580C),
                              iconColor: Colors.white,
                              title: 'Primary Currency',
                              subtitle: profileViewModel.currencyDisplayLabel(
                                accountsViewModel.primaryCurrency,
                              ),
                              onTap: () {},
                            ),
                            _SettingsRow(
                              icon: Icons.notifications_outlined,
                              iconBackground: const Color(0xFF9333EA),
                              iconColor: Colors.white,
                              title: 'Budget Limit Alerts',
                              subtitle: 'Notify at 80% and 100% threshold',
                              trailing: Switch(
                                value: profileViewModel.budgetAlertsEnabled,
                                onChanged:
                                    profileViewModel.setBudgetAlertsEnabled,
                                activeThumbColor: Theme.of(context)
                                    .colorScheme
                                    .onPrimary,
                                activeTrackColor: Theme.of(context)
                                    .colorScheme
                                    .primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.lg,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _SettingsGroupCard(
                          children: [
                            _SettingsRow(
                              icon: Icons.settings_outlined,
                              iconBackground: const Color(0xFF475569),
                              iconColor: Colors.white,
                              title: 'App Settings',
                              subtitle:
                                  'Preferences, dark theme & notifications',
                              onTap:
                                  onOpenAppSettings ??
                                  () => _openAppSettingsScreen(context),
                            ),
                            _SettingsRow(
                              icon: Icons.description_outlined,
                              iconBackground: const Color(0xFF0EA5E9),
                              iconColor: Colors.white,
                              title: 'Download Statements',
                              subtitle: 'Monthly PDF & CSV tax reports',
                              onTap: () {},
                            ),
                            _SettingsRow(
                              icon: Icons.history_rounded,
                              iconBackground: const Color(0xFF7C3AED),
                              iconColor: Colors.white,
                              title: 'Transaction History',
                              subtitle:
                                  'Overall information of transaction History',
                              onTap: onOpenTransactions ?? () {},
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        0,
                        AppSpacing.md,
                        AppSpacing.lg,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _LogOutButton(
                          onPressed: () async {
                            final Future<void> Function()? signOut = onSignOut;
                            if (signOut == null) {
                              return;
                            }
                            Navigator.of(
                              context,
                            ).popUntil((Route<dynamic> route) => route.isFirst);
                            await signOut();
                          },
                        ),
                      ),
                    ),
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

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Text(
      'Profile',
      style: textTheme.headlineMedium?.copyWith(
        color: colorScheme.onSurface,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    );
  }
}

class _FloatingUserIdentity extends StatelessWidget {
  const _FloatingUserIdentity({required this.name, required this.email});

  final String name;
  final String email;

  String get _initials {
    final List<String> parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) {
      return 'U';
    }
    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.45),
                width: 1.5,
              ),
            ),
            child: SizedBox(
              width: 56,
              height: 56,
              child: Center(
                child: Text(
                  _initials,
                  style: textTheme.titleMedium?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colorScheme.brightness == Brightness.dark
                  ? Colors.white.withValues(alpha: 0.06)
                  : colorScheme.surfaceContainerHigh,
              shape: BoxShape.circle,
              border: Border.all(
                color: colorScheme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.10)
                    : colorScheme.outlineVariant,
              ),
            ),
            child: SizedBox(
              width: 34,
              height: 34,
              child: Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileStatsCard extends StatelessWidget {
  const _ProfileStatsCard({
    required this.linkedBanksCount,
    required this.budgetMode,
    required this.cribScore,
    required this.cribRating,
  });

  final String linkedBanksCount;
  final String budgetMode;
  final int cribScore;
  final String cribRating;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.surfaceContainerHigh,
        shape: AppShapes.squircle(
          20,
          side: BorderSide(
            color: colorScheme.brightness == Brightness.dark
                ? Colors.white.withValues(alpha: 0.08)
                : colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: _StatColumn(
                  value: linkedBanksCount,
                  label: 'Linked Banks',
                ),
              ),
              VerticalDivider(
                width: 16,
                thickness: 1,
                color: colorScheme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.06)
                    : colorScheme.outlineVariant,
              ),
              Expanded(
                child: _StatColumn(value: budgetMode, label: 'Budget Mode'),
              ),
              VerticalDivider(
                width: 16,
                thickness: 1,
                color: colorScheme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.06)
                    : colorScheme.outlineVariant,
              ),
              Expanded(
                child: _StatColumn(
                  value: '$cribScore',
                  badgeLabel: cribRating,
                  label: 'CRIB Score',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({
    required this.value,
    required this.label,
    this.badgeLabel,
  });

  final String value;
  final String label;
  final String? badgeLabel;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (badgeLabel != null) ...[
                const SizedBox(width: 5),
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.16),
                    shape: const StadiumBorder(),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      badgeLabel!,
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsGroupCard extends StatelessWidget {
  const _SettingsGroupCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(
        20,
        side: BorderSide(
          color: colorScheme.brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.08)
              : colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                indent: 68,
                endIndent: AppSpacing.md,
                color: colorScheme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.06)
                    : colorScheme.outlineVariant,
              ),
          ],
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.iconBackground,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 14,
          ),
          child: Row(
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: iconBackground,
                  shape: AppShapes.squircle(11),
                ),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(icon, color: iconColor, size: 20),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
                    size: 18,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.isActive});

  final String label;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: isActive
            ? colorScheme.primary.withValues(alpha: 0.16)
            : colorScheme.brightness == Brightness.dark
            ? Colors.white.withValues(alpha: 0.06)
            : colorScheme.surfaceContainerHighest,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          label,
          style: textTheme.labelSmall?.copyWith(
            color: isActive
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _LogOutButton extends StatelessWidget {
  const _LogOutButton({required this.onPressed});

  static const Color _logoutRed = Color(0xFFE05252);
  static const Color _darkLogoutFill = Color(0xFF181012);

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color accentRed = isDark ? _logoutRed : colorScheme.error;

    return Material(
      color: isDark
          ? _darkLogoutFill
          : colorScheme.error.withValues(alpha: 0.08),
      shape: AppShapes.squircle(
        AppSpacing.md,
        side: BorderSide(color: accentRed, width: 1.25),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.logout_rounded, color: accentRed, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Log Out',
                style: textTheme.titleSmall?.copyWith(
                  color: accentRed,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
