/// Maps a bank SMS format (and optional masked account reference) to a
/// persistent Dhare [accountId].
class SmsAccountMapping {
  /// Creates an immutable [SmsAccountMapping].
  const SmsAccountMapping({
    required this.id,
    required this.bankFormat,
    this.accountReferenceNormalized = '',
    required this.accountId,
    this.allowAutoSync = false,
    this.isActive = true,
    required this.createdAt,
  });

  /// Unique mapping identifier.
  final String id;

  /// Bank format key (for example, `'bankOfCeylon'`).
  final String bankFormat;

  /// Normalized masked account reference, or `''` for a bank-wide default.
  final String accountReferenceNormalized;

  /// Target Dhare account ID in `account_entries`.
  final String accountId;

  /// Whether this mapping is trusted for Auto-Sync recording.
  ///
  /// Bank-wide defaults (`accountReferenceNormalized.isEmpty`) default to
  /// `false` until explicitly opted in by the user.
  final bool allowAutoSync;

  /// Whether this mapping is active.
  final bool isActive;

  /// Creation timestamp.
  final DateTime createdAt;

  /// Whether this mapping is a bank-wide default without a specific account ref.
  bool get isBankWideDefault => accountReferenceNormalized.trim().isEmpty;

  /// Normalizes a raw account reference for deterministic uniqueness checks.
  static String normalizeAccountReference(String? raw) {
    if (raw == null) {
      return '';
    }
    return raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9*]'), '');
  }

  /// Returns a copy with updated fields.
  SmsAccountMapping copyWith({
    String? id,
    String? bankFormat,
    String? accountReferenceNormalized,
    String? accountId,
    bool? allowAutoSync,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return SmsAccountMapping(
      id: id ?? this.id,
      bankFormat: bankFormat ?? this.bankFormat,
      accountReferenceNormalized:
          accountReferenceNormalized ?? this.accountReferenceNormalized,
      accountId: accountId ?? this.accountId,
      allowAutoSync: allowAutoSync ?? this.allowAutoSync,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
