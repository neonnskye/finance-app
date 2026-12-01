import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/account_repository.dart';
import '../../../../domain/models/account.dart';

class AccountsViewModel extends ChangeNotifier {
  AccountsViewModel({required this._accountRepository});

  final AccountRepository _accountRepository;

  List<Account> get accounts => _accountRepository.getAccounts();
}
