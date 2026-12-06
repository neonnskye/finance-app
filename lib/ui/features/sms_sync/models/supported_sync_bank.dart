/// Selectable bank options supported in the SMS Sync bank setup UI.
///
/// Display labels are kept separate from internal [id] keys so existing
/// persisted mappings (such as `bankOfCeylon`) remain compatible without altering
/// SMS parser rules or database schemas.
class SupportedSyncBank {
  /// Creates a [SupportedSyncBank].
  const SupportedSyncBank({required this.id, required this.displayName});

  /// Stable internal identifier persisted in `SmsAccountMapping.bankFormat`.
  final String id;

  /// Human-readable bank label shown in setup dropdowns and mapping rows.
  final String displayName;

  /// Canonical seven bank choices exposed in Bank Account setup.
  static const List<SupportedSyncBank> selectableBanks = [
    SupportedSyncBank(id: 'bankOfCeylon', displayName: 'Bank of Ceylon (BOC)'),
    SupportedSyncBank(
      id: 'commercialBankOfCeylon',
      displayName: 'Commercial Bank of Ceylon (COMB)',
    ),
    SupportedSyncBank(
      id: 'hattonNationalBank',
      displayName: 'Hatton National Bank (HNB)',
    ),
    SupportedSyncBank(id: 'peoplesBank', displayName: "People's Bank (PB)"),
    SupportedSyncBank(id: 'sampathBank', displayName: 'Sampath Bank (SAMP)'),
    SupportedSyncBank(id: 'seylanBank', displayName: 'Seylan Bank'),
    SupportedSyncBank(
      id: 'panAsiaBank',
      displayName: 'Pan Asia Banking Corporation (PABC)',
    ),
  ];

  /// Returns the [SupportedSyncBank] matching [id], or `null` if absent.
  static SupportedSyncBank? tryById(String id) {
    final String trimmed = id.trim();
    for (final SupportedSyncBank bank in selectableBanks) {
      if (bank.id == trimmed) {
        return bank;
      }
    }
    return null;
  }

  /// Resolves a display label for [bankFormatId], falling back to
  /// [legacyResolver] and then the raw identifier.
  static String displayNameForId(
    String bankFormatId, {
    String? Function(String id)? legacyResolver,
  }) {
    final SupportedSyncBank? bank = tryById(bankFormatId);
    if (bank != null) {
      return bank.displayName;
    }
    final String? legacyName = legacyResolver?.call(bankFormatId);
    if (legacyName != null && legacyName.isNotEmpty) {
      return legacyName;
    }
    return bankFormatId;
  }
}
