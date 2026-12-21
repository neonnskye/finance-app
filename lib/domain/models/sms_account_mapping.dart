/// Maps a bank SMS format (and optional masked account reference) to a
/// target account type (`'savings'` / `'current'`) and/or a persistent Dhare
/// [accountId].
class SmsAccountMapping {
  /// Creates an immutable [SmsAccountMapping].
  const SmsAccountMapping({
    required this.id,
    required this.bankFormat,
    this.accountReferenceNormalized = '',
    this.accountId,
    this.targetAccountType,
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

  /// Optional linked Dhare account ID in `account_entries`.
  final String? accountId;

  /// Preferred bank account type (`'savings'` or `'current'`), if configured.
  final String? targetAccountType;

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

  /// Normalizes [raw] into `'savings'`, `'current'`, or `null`.
  static String? normalizeTargetAccountType(String? raw) {
    final String normalized = raw?.trim().toLowerCase() ?? '';
    if (normalized == 'savings' || normalized == 'current') {
      return normalized;
    }
    return null;
  }

  /// Returns a copy with updated fields.
  SmsAccountMapping copyWith({
    String? id,
    String? bankFormat,
    String? accountReferenceNormalized,
    String? accountId,
    bool clearAccountId = false,
    String? targetAccountType,
    bool clearTargetAccountType = false,
    bool? allowAutoSync,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return SmsAccountMapping(
      id: id ?? this.id,
      bankFormat: bankFormat ?? this.bankFormat,
      accountReferenceNormalized:
          accountReferenceNormalized ?? this.accountReferenceNormalized,
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      targetAccountType: clearTargetAccountType
          ? null
          : (targetAccountType ?? this.targetAccountType),
      allowAutoSync: allowAutoSync ?? this.allowAutoSync,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
