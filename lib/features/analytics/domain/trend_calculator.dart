/// Period-over-period change result. Money values stay `int` cents; percentage
/// change is `double?` (`null` when `previousAmount == 0`).
class TrendResult {
  /// Creates an immutable [TrendResult].
  const TrendResult({
    required this.currentAmount,
    required this.previousAmount,
    required this.differenceAmount,
    required this.percentageChange,
  });

  /// Current period total in integer cents.
  final int currentAmount;

  /// Previous period total in integer cents.
  final int previousAmount;

  /// Signed delta (`currentAmount - previousAmount`) in integer cents.
  final int differenceAmount;

  /// Percentage change vs [previousAmount], or `null` when `previousAmount == 0`.
  final double? percentageChange;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TrendResult &&
            other.currentAmount == currentAmount &&
            other.previousAmount == previousAmount &&
            other.differenceAmount == differenceAmount &&
            other.percentageChange == percentageChange);
  }

  @override
  int get hashCode => Object.hash(
    currentAmount,
    previousAmount,
    differenceAmount,
    percentageChange,
  );
}

/// Pure-Dart calculator for period-over-period percentage change.
class TrendCalculator {
  /// Creates a [TrendCalculator].
  const TrendCalculator();

  /// Computes the difference and percentage change between [currentAmount] and
  /// [previousAmount].
  ///
  /// Returns `percentageChange == null` when [previousAmount] is `0` to avoid
  /// infinity or `NaN`.
  TrendResult calculate({
    required int currentAmount,
    required int previousAmount,
  }) {
    final int diff = currentAmount - previousAmount;
    final double? pct = previousAmount == 0
        ? null
        : (diff / previousAmount) * 100.0;
    return TrendResult(
      currentAmount: currentAmount,
      previousAmount: previousAmount,
      differenceAmount: diff,
      percentageChange: pct,
    );
  }
}
