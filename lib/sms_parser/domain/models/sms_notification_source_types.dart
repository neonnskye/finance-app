/// User actions triggered from a Dhare SMS notification.
enum SmsConfirmationActionType {
  accept(wireValue: 'accept'),
  review(wireValue: 'review'),
  dismiss(wireValue: 'dismiss'),
  viewDetails(wireValue: 'viewDetails');

  const SmsConfirmationActionType({required this.wireValue});

  /// Canonical wire action name exchanged across Android platform channels.
  final String wireValue;

  /// Resolves an [SmsConfirmationActionType] from an untyped platform string.
  static SmsConfirmationActionType? tryFromWireValue(Object? raw) {
    if (raw is! String) {
      return null;
    }
    final String normalized = raw.trim();
    for (final SmsConfirmationActionType value in values) {
      if (value.wireValue == normalized) {
        return value;
      }
    }
    return null;
  }
}
