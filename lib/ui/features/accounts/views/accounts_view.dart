import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../view_models/accounts_view_model.dart';
import 'widgets/account_card.dart';

class AccountsView extends StatelessWidget {
  const AccountsView({super.key, required this.viewModel});

  final AccountsViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final accounts = viewModel.accounts;

    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 32, 20, 24),
                child: Text(
                  'Accounts',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.separated(
                itemCount: accounts.length + 1,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(height: 14),
                itemBuilder: (BuildContext context, int index) {
                  if (index == accounts.length) {
                    return const _AddAccountTile();
                  }
                  return AccountCard(account: accounts[index]);
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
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
    return Container(
      height: 96,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.outline, width: 1.5),
      ),
      child: const Center(
        child: Icon(Icons.add, color: AppColors.textSecondary, size: 28),
      ),
    );
  }
}
