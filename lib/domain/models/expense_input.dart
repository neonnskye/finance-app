import 'category.dart';
import 'currency.dart';

class NewExpenseData {
  const NewExpenseData({
    required this.amountCents,
    required this.merchant,
    required this.category,
    required this.accountId,
    required this.currency,
    required this.createdAt,
    this.type = TransactionType.expense,
  });

  final int amountCents;
  final String merchant;
  final CategoryItem category;
  final String accountId;
  final Currency currency;
  final DateTime createdAt;
  final TransactionType type;

  double get amount => amountCents / 100.0;
}
