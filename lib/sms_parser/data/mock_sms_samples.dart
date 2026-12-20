/// A fictional bank SMS sample used to test format detection and parsing.
class MockSmsSample {
  /// Creates an immutable [MockSmsSample].
  const MockSmsSample({
    required this.id,
    required this.title,
    required this.sender,
    required this.scenario,
    required this.message,
  });

  /// Unique identifier for this mock SMS sample.
  final String id;

  /// Short descriptive title for display in the demo selector UI.
  final String title;

  /// Simulated SMS sender ID (for example, `'LANKACREST'`).
  final String sender;

  /// Short category label describing what this sample exercises.
  final String scenario;

  /// Raw fictional SMS body text.
  final String message;
}

/// Curated collection of fictional bank SMS messages for the standalone demo.
abstract final class MockSmsSamples {
  /// All predefined mock SMS samples covering normal and edge-case inputs.
  static const List<MockSmsSample> all = [
    MockSmsSample(
      id: 'sms_debit_lkr',
      title: 'Debit Purchase (LKR)',
      sender: 'LANKACREST',
      scenario: 'Debit • LKR • Account Ref',
      message:
          'Lanka Crest Bank: A/C ****4102 debited by LKR 4,850.00 on '
          '2026-11-18 14:22 at Green Valley Mart. Avl Bal: LKR 52,150.00.',
    ),
    MockSmsSample(
      id: 'sms_credit_lkr',
      title: 'Salary Credit (LKR)',
      sender: 'SERENDIB',
      scenario: 'Credit • Rs. • Account Ref',
      message:
          'Serendib Trust: Your Acct XX-7890 has been credited with '
          'Rs. 85,000.00 on 18/11/2026 09:05 - Salary Deposit from '
          'Crestline Tech. Bal: Rs. 118,400.00.',
    ),
    MockSmsSample(
      id: 'sms_atm_withdrawal',
      title: 'ATM Cash Withdrawal',
      sender: 'HORIZONBNK',
      scenario: 'ATM • Debit • Card Ref',
      message:
          'Ceylon Horizon Bank: ATM Cash Withdrawal of LKR 10,000.00 using '
          'Card ending 3318 at Kandy Central ATM on 19-Nov-2026 17:40. '
          'Avl Bal LKR 24,500.00.',
    ),
    MockSmsSample(
      id: 'sms_pos_usd',
      title: 'POS Card Payment (USD)',
      sender: 'LANKACREST',
      scenario: 'POS • USD • Card Ref',
      message:
          'Lanka Crest Bank: POS Purchase of USD 29.99 on Card •••• 6541 at '
          'CloudHost Studio on 2026-11-20 11:15. Ref #LC90421.',
    ),
    MockSmsSample(
      id: 'sms_bill_no_account',
      title: 'Utility Bill Payment',
      sender: 'SERENDIB',
      scenario: 'Bill • LKR • No Account Ref',
      message:
          'Serendib Trust: Bill payment of Rs 3,240.00 to Starlight Telecom '
          'completed on 21/11/2026 08:30. Thank you for banking with us.',
    ),
    MockSmsSample(
      id: 'sms_credit_usd_no_account',
      title: 'Incoming Transfer (USD)',
      sender: 'HORIZONBNK',
      scenario: r'Credit • $ • No Account Ref',
      message:
          r'Ceylon Horizon Bank: Incoming transfer of $240.50 received from '
          'Northwind Design Co on 2026-11-22 16:05. Ref: HW8821.',
    ),
    MockSmsSample(
      id: 'sms_missing_date',
      title: 'Card Purchase (Missing Date)',
      sender: 'LANKACREST',
      scenario: 'Missing Date • LKR',
      message:
          'Lanka Crest Bank: Purchase of LKR 1,750.00 approved on Card '
          '****4102 at Metro Roast Cafe. Avl Bal: LKR 50,400.00.',
    ),
    MockSmsSample(
      id: 'sms_malformed',
      title: 'Incomplete / Malformed SMS',
      sender: 'SERENDIB',
      scenario: 'Malformed • Invalid Amount',
      message:
          'Serendib Trust: Txn alert for A/C XX-7890 amount LKR --- at '
          'Merchant unavailable. Please contact support if unrecognized.',
    ),
    MockSmsSample(
      id: 'sms_unknown_format',
      title: 'Unknown Bank Format',
      sender: 'ALERTMSG',
      scenario: 'Unknown Format',
      message:
          'Payment notice: You paid 5,500 towards Harbour Club membership '
          'today. Keep this message for your records.',
    ),
  ];
}
