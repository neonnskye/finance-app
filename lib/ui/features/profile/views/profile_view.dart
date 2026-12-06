import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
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
  });

  final ProfileViewModel profileViewModel;
  final AccountsViewModel accountsViewModel;
  final VoidCallback? onOpenTransactions;
  final VoidCallback? onOpenSmsSync;

  Future<void> _openAccountsScreen(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            AccountsView(viewModel: accountsViewModel),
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
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.profile,
        onTabSelected: (AppNavTab tab) {
          if (tab == AppNavTab.overview) {
            Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
          } else if (tab == AppNavTab.budget) {
            _openAccountsScreen(context);
          }
        },
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: combined,
          builder: (BuildContext context, Widget? child) {
            final List<Account> bankAccounts = accountsViewModel.bankAccounts;
            final String bankNames = bankAccounts.isEmpty
                ? 'No bank accounts linked'
                : bankAccounts.map((Account a) => a.name).join(', ');
            final int bankCount = bankAccounts.length;
            final String bankCountLabel =
                '$bankCount ${bankCount == 1 ? 'Account' : 'Accounts'}';

            return CustomScrollView(
              slivers: [
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(child: _ProfileHeader()),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _UserIdentityCard(
                      name: profileViewModel.userName,
                      email: profileViewModel.userEmail,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    12,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _ProfileStatsCard(
                      linkedBanksLabel: bankCountLabel,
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
                          icon: Icons.home_outlined,
                          iconBackground: const Color(0xFF17253B),
                          iconColor: const Color(0xFF38BDF8),
                          title: 'Bank Accounts',
                          subtitle: bankNames,
                          onTap: () => _openAccountsScreen(context),
                        ),
                        _SettingsRow(
                          icon: Icons.sms_outlined,
                          iconBackground: const Color(0xFF17220B),
                          iconColor: AppColors.lime,
                          iconBorderColor: AppColors.lime.withValues(
                            alpha: 0.6,
                          ),
                          title: 'Bank SMS Auto-Sync',
                          subtitle: profileViewModel.smsSyncSubtitle,
                          subtitleColor: AppColors.lime,
                          trailing: _StatusPill(
                            label: profileViewModel.smsSyncStatusBadge,
                            isActive: profileViewModel.isSmsSyncEnabled,
                          ),
                          onTap:
                              onOpenSmsSync ??
                              (profileViewModel.hasSmsSyncCoordinator
                                  ? () => profileViewModel.setSmsSyncEnabled(
                                      !profileViewModel.isSmsSyncEnabled,
                                    )
                                  : () {}),
                        ),
                        _SettingsRow(
                          icon: Icons.currency_exchange_rounded,
                          iconBackground: const Color(0xFF2B2210),
                          iconColor: const Color(0xFFF59E0B),
                          title: 'Primary Currency',
                          subtitle: profileViewModel.currencyDisplayLabel(
                            accountsViewModel.primaryCurrency,
                          ),
                          onTap: () {},
                        ),
                        _SettingsRow(
                          icon: Icons.notifications_outlined,
                          iconBackground: const Color(0xFF231936),
                          iconColor: const Color(0xFFA855F7),
                          title: 'Budget Limit Alerts',
                          subtitle: 'Notify at 80% and 100% threshold',
                          trailing: Switch(
                            value: profileViewModel.budgetAlertsEnabled,
                            onChanged: profileViewModel.setBudgetAlertsEnabled,
                            activeThumbColor: AppColors.onLime,
                            activeTrackColor: AppColors.lime,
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
                          iconBackground: const Color(0xFF1F242D),
                          iconColor: AppColors.lime,
                          title: 'App Settings',
                          subtitle: 'Preferences, dark theme & notifications',
                          onTap: () {},
                        ),
                        _SettingsRow(
                          icon: Icons.description_outlined,
                          iconBackground: const Color(0xFF1F242D),
                          iconColor: AppColors.darkOnSurfaceVariant,
                          title: 'Download Statements',
                          subtitle: 'Monthly PDF & CSV tax reports',
                          onTap: () {},
                        ),
                        _SettingsRow(
                          icon: Icons.history_rounded,
                          iconBackground: const Color(0xFF1F242D),
                          iconColor: const Color(0xFFA855F7),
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
                    child: _LogOutButton(onPressed: () {}),
                  ),
                ),
              ],
            );
          },
        ),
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
      ),
    );
  }
}

class _UserIdentityCard extends StatelessWidget {
  const _UserIdentityCard({required this.name, required this.email});

  final String name;
  final String email;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: colorScheme.primary, width: 1.25),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                shape: BoxShape.circle,
                border: Border.all(color: colorScheme.primary, width: 2),
              ),
              child: SizedBox(
                width: 62,
                height: 62,
                child: Icon(
                  Icons.person_outline_rounded,
                  color: colorScheme.primary,
                  size: 34,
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
          ],
        ),
      ),
    );
  }
}

class _ProfileStatsCard extends StatelessWidget {
  const _ProfileStatsCard({
    required this.linkedBanksLabel,
    required this.budgetMode,
    required this.cribScore,
    required this.cribRating,
  });

  final String linkedBanksLabel;
  final String budgetMode;
  final int cribScore;
  final String cribRating;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Expanded(
                child: _StatColumn(
                  label: 'Linked Banks',
                  value: linkedBanksLabel,
                ),
              ),
              VerticalDivider(
                width: 16,
                thickness: 1,
                color: colorScheme.outlineVariant,
              ),
              Expanded(
                child: _StatColumn(label: 'Budget Mode', value: budgetMode),
              ),
              VerticalDivider(
                width: 16,
                thickness: 1,
                color: colorScheme.outlineVariant,
              ),
              Expanded(
                child: _StatColumn(
                  label: 'CRIB Score',
                  value: '$cribScore',
                  valueSuffix: ' $cribRating',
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
    required this.label,
    required this.value,
    this.valueSuffix,
  });

  final String label;
  final String value;
  final String? valueSuffix;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (valueSuffix != null)
                  TextSpan(
                    text: valueSuffix,
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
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

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        child: Column(
          children: [
            for (int i = 0; i < children.length; i++) ...[
              children[i],
              if (i < children.length - 1)
                Divider(
                  height: 1,
                  indent: 66,
                  endIndent: AppSpacing.md,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                ),
            ],
          ],
        ),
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
    this.iconBorderColor,
    this.subtitleColor,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final Color? iconBorderColor;
  final String title;
  final String subtitle;
  final Color? subtitleColor;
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
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: const BorderRadius.all(Radius.circular(10)),
                  border: iconBorderColor != null
                      ? Border.all(color: iconBorderColor!)
                      : null,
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
                        color: subtitleColor ?? colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    color: colorScheme.primary,
                    size: 22,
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
    final bool usePrimaryFill = isActive || label == 'Setup';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: usePrimaryFill
            ? colorScheme.primary
            : colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Text(
          label,
          style: textTheme.labelMedium?.copyWith(
            color: usePrimaryFill
                ? colorScheme.onPrimary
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
  static const Color _logoutFill = Color(0xFF181012);

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: _logoutFill,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppSpacing.md)),
        side: BorderSide(color: _logoutRed, width: 1.25),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.logout_rounded, color: _logoutRed, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Log Out',
                style: textTheme.titleSmall?.copyWith(
                  color: _logoutRed,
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
