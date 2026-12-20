import 'package:material_ui/material_ui.dart';

import 'currency.dart';

/// Account classification in Dhare.
enum AccountType { bank, cash }

/// Immutable representation of a Dhare bank account or cash wallet.
///
/// [balanceMinor] is the canonical integer minor-unit balance. Legacy
/// `double` [balance] inputs remain supported for compatibility and convert at
/// access time using [currency.minorUnitsFactor].
class Account {
  /// Creates an [Account].
  ///
  /// Supply [balanceMinor] (preferred) or legacy [balance].
  const Account({
    required this.id,
    required this.name,
    required this.color,
    int? balanceMinor,
    double? balance,
    required this.currency,
    this.type = AccountType.bank,
    this.subtitle,
    this.transactionCount = 0,
    this.isPrimary = false,
  }) : assert(
         balanceMinor != null || balance != null,
         'Either balanceMinor or balance must be provided',
       ),
       assert(
         balanceMinor == null || balance == null,
         'Provide either balanceMinor or balance, not both',
       ),
       assert(
         balance == null ||
             (balance > double.negativeInfinity && balance < double.infinity),
         'Legacy balance must be a finite number',
       ),
       _balanceMinor = balanceMinor,
       _legacyBalance = balance;

  /// Unique account identifier.
  final String id;

  /// Display name of the bank or wallet.
  final String name;

  /// Accent color for UI cards and badges.
  final Color color;

  final int? _balanceMinor;
  final double? _legacyBalance;

  /// Account currency.
  final Currency currency;

  /// Whether this is a bank account or cash wallet.
  final AccountType type;

  /// Optional descriptive subtitle (for example, `'Savings •••• 4821'`).
  final String? subtitle;

  /// Number of recorded transactions associated with this account.
  final int transactionCount;

  /// Whether this is the user's primary account.
  final bool isPrimary;

  /// Canonical balance in integer minor units (for example, cents).
  int get balanceMinor =>
      _balanceMinor ?? currency.minorUnitsFromLegacyDouble(_legacyBalance!);

  /// Balance in major currency units derived from [balanceMinor].
  double get balance => _balanceMinor != null
      ? currency.toMajorDouble(_balanceMinor)
      : _legacyBalance!;

  /// Whether this account represents physical cash (such as Cash on Hand)
  /// rather than a bank or digital account.
  ///
  /// Legitimate bank accounts that were misclassified with [AccountType.cash]
  /// remain eligible unless they carry physical cash/wallet naming cues.
  bool get isPhysicalCashWallet {
    final String lowerId = id.trim().toLowerCase();
    final String lowerName = name.trim().toLowerCase();
    final String lowerSubtitle = subtitle?.trim().toLowerCase() ?? '';
    if (lowerId == 'acc_cash' ||
        lowerName == 'cash on hand' ||
        lowerName == 'cash' ||
        lowerName == 'petty cash' ||
        lowerName == 'cash wallet' ||
        lowerName == 'physical wallet' ||
        lowerSubtitle.contains('physical wallet')) {
      return true;
    }
    if (type != AccountType.cash) {
      return false;
    }
    final RegExp cashCue = RegExp(r'\b(?:cash|wallet|petty|pocket)\b');
    final RegExp bankCue = RegExp(
      r'\b(?:bank|savings|current|checking|cheque|card|boc|comb|hnb|pb|samp|sampath|seylan|pabc|ndb|dfcc|nsb|hsbc|ntb|account)\b',
    );
    final String combined = '$lowerName $lowerSubtitle';
    return cashCue.hasMatch(combined) && !bankCue.hasMatch(combined);
  }

  /// Returns a copy of this account with updated fields.
  Account copyWith({
    String? id,
    String? name,
    Color? color,
    int? balanceMinor,
    double? balance,
    Currency? currency,
    AccountType? type,
    String? subtitle,
    int? transactionCount,
    bool? isPrimary,
  }) {
    if (balanceMinor != null && balance != null) {
      throw ArgumentError('Provide either balanceMinor or balance, not both.');
    }
    if (balance != null && !balance.isFinite) {
      throw ArgumentError.value(
        balance,
        'balance',
        'Legacy balance must be a finite number.',
      );
    }

    final Currency nextCurrency = currency ?? this.currency;
    final int nextBalanceMinor =
        balanceMinor ??
        (balance != null
            ? nextCurrency.minorUnitsFromLegacyDouble(balance)
            : this.balanceMinor);

    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      balanceMinor: nextBalanceMinor,
      currency: nextCurrency,
      type: type ?? this.type,
      subtitle: subtitle ?? this.subtitle,
      transactionCount: transactionCount ?? this.transactionCount,
      isPrimary: isPrimary ?? this.isPrimary,
    );
  }
}
