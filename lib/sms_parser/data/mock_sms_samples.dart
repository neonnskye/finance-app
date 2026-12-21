/// A sample bank SMS message used to test format detection and parsing.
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

  /// Simulated SMS sender ID (for example, `'BOC'`).
  final String sender;

  /// Short category label describing what this sample exercises.
  final String scenario;

  /// Raw sample SMS body text.
  final String message;
}

/// Curated collection of sample bank SMS messages for the standalone demo.
abstract final class MockSmsSamples {
  /// Predefined SMS samples covering the seven supported banks and edge cases.
  static const List<MockSmsSample> all = [
    MockSmsSample(
      id: 'sms_hnb_purchase',
      title: 'HNB Purchase Debit (LKR)',
      sender: 'SMS Alert',
      scenario: 'Debit • LKR • Account Ref • Balance',
      message:
          'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
          'Location:SUPER MART               , LK,'
          'Amount(Approx.):4530.00 LKR,Av.Bal:7792.66 LKR,'
          'Date:16.11.26,Time:20:33, Hot Line:0112462462',
    ),
    MockSmsSample(
      id: 'sms_pb_cdm_credit',
      title: "People's Bank CDM Credit",
      sender: 'SMS Alert',
      scenario: 'Credit • Rs. • Account Ref • Balance',
      message:
          'Dear Sir/Madam, Your A/C 053-2001****18 has been Credited by '
          'Rs. 1000.00 (CDM @09:20 04/09/2026 at Nawalapitiya).'
          '[Av_Bal: Rs. 91593.63 as of SMS]',
    ),
    MockSmsSample(
      id: 'sms_sampath_atm_debit',
      title: 'Sampath ATM Debit (LKR)',
      sender: 'SMS Alert',
      scenario: 'ATM • Debit • Account Ref',
      message:
          'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
          '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
          '-Do not Share OTP',
    ),
    MockSmsSample(
      id: 'sms_sampath_credit',
      title: 'Sampath Credit (LKR)',
      sender: 'SMS Alert',
      scenario: 'Credit • LKR • Account Ref',
      message:
          'LKR 3,000.00 credited to AC 8122 for paari kandy '
          '09/11/2026 11:52:49 To Inq Call 0112303050 Get protected '
          '-Do not Share OTP',
    ),
    MockSmsSample(
      id: 'sms_boc_debit',
      title: 'BOC Online Transfer Debit',
      sender: 'BOC',
      scenario: 'Debit • Rs • Missing Date Warning',
      message:
          'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 5779.13 - Thank you for banking with BOC',
    ),
    MockSmsSample(
      id: 'sms_comb_card_purchase',
      title: 'COMB Card Purchase (LKR)',
      sender: 'SMS Alert',
      scenario: 'POS • LKR • Card Ref',
      message:
          'Dear Cardholder, Purchase at My Fees lk Visa Master COLOMBO 01 LK '
          'for LKR 22,500.00 on 15/07/26 08:09 PM has been authorised on '
          'your debit card ending #**.',
    ),
    MockSmsSample(
      id: 'sms_pabc_ceft_debit',
      title: 'PABC CEFT Debit (LKR)',
      sender: 'SMS Alert',
      scenario: 'Debit • Rs. • Balance • No Year',
      message:
          'Yr A/C **1000 Debited  Rs. 3,935.00:'
          '[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] on 23-11 '
          '20:56:40\nAs of available bal :Rs. 21,394.56 -0114667222',
    ),
    MockSmsSample(
      id: 'sms_seylan_debit',
      title: 'Seylan Bank Debit (LKR)',
      sender: 'SMS Alert',
      scenario: 'Debit • LKR • Account Ref',
      message:
          'Your Account 036012815850120 was debited by LKR 9,500.00 '
          'DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. '
          'SEYLAN SMS ALERT',
    ),
    MockSmsSample(
      id: 'sms_malformed',
      title: 'Incomplete / Malformed SMS',
      sender: 'BOC',
      scenario: 'Malformed • Missing Amount',
      message:
          'Online Transfer Debit Rs --- From A/C No XXXXXXXXXX906. '
          'Balance available Rs 5779.13 - Thank you for banking with BOC',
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
