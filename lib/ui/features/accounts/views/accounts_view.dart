import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../core/theme/app_theme.dart';
import '../view_models/accounts_view_model.dart';
import 'widgets/account_card.dart';

class AccountsView extends StatelessWidget {
  const AccountsView({super.key, required this.viewModel});

  final AccountsViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final List<Account> accounts = viewModel.accounts;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              sliver: SliverToBoxAdapter(
                child: Text('Accounts', style: textTheme.headlineLarge),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              sliver: SliverList.separated(
                itemCount: accounts.length + 1,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (BuildContext context, int index) {
                  if (index == accounts.length) {
                    return const _AddAccountTile();
                  }
                  return AccountCard(account: accounts[index]);
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
          ],
        ),
      ),
    );
  }
}

class _AddAccountTile extends StatelessWidget {
  const _AddAccountTile();

  @override
  Widget build(BuildContext context) {
    return Card.outlined(
      color: Theme.of(context).colorScheme.surface,
      child: const SizedBox(
        height: AppSizes.addAccountTile,
        child: Center(child: Icon(Icons.add)),
      ),
    );
  }
}
