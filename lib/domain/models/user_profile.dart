/// Authenticated user profile backed by Supabase Auth and Postgres `profiles`.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    required this.fullName,
    this.phoneNumber = '',
    this.primaryCurrency = 'LKR',
  });

  final String id;
  final String email;
  final String fullName;
  final String phoneNumber;
  final String primaryCurrency;

  /// Non-empty display name, falling back to the email prefix when blank.
  String get displayName {
    final String trimmed = fullName.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    final int atIndex = email.indexOf('@');
    return atIndex > 0 ? email.substring(0, atIndex) : 'User';
  }

  factory UserProfile.fromMap(Map<String, Object?> map) {
    return UserProfile(
      id: (map['id'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      fullName: (map['full_name'] as String?) ?? '',
      phoneNumber: (map['phone_number'] as String?) ?? '',
      primaryCurrency: (map['primary_currency'] as String?) ?? 'LKR',
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is UserProfile &&
            other.id == id &&
            other.email == email &&
            other.fullName == fullName &&
            other.phoneNumber == phoneNumber &&
            other.primaryCurrency == primaryCurrency);
  }

  @override
  int get hashCode =>
      Object.hash(id, email, fullName, phoneNumber, primaryCurrency);
}
