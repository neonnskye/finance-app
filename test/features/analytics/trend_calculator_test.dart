import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/domain/trend_calculator.dart';

void main() {
  const TrendCalculator calculator = TrendCalculator();

  group('TrendCalculator', () {
    test('computes positive and negative percentage changes', () {
      final TrendResult up = calculator.calculate(
        currentAmount: 500000,
        previousAmount: 400000,
      );
      expect(up.differenceAmount, 100000);
      expect(up.percentageChange, closeTo(25.0, 0.0001));

      final TrendResult down = calculator.calculate(
        currentAmount: 300000,
        previousAmount: 400000,
      );
      expect(down.differenceAmount, -100000);
      expect(down.percentageChange, closeTo(-25.0, 0.0001));
    });

    test('returns null percentageChange when previousAmount is 0', () {
      final TrendResult fromZero = calculator.calculate(
        currentAmount: 250000,
        previousAmount: 0,
      );
      expect(fromZero.differenceAmount, 250000);
      expect(fromZero.percentageChange, isNull);

      final TrendResult bothZero = calculator.calculate(
        currentAmount: 0,
        previousAmount: 0,
      );
      expect(bothZero.differenceAmount, 0);
      expect(bothZero.percentageChange, isNull);
    });
  });
}
