import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/domain/period.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_reference_date_provider.dart';

void main() {
  group('PeriodHelper (Asia/Colombo UTC+05:30, Monday week start)', () {
    test('maps UTC+05:30 boundary timestamps into the next Colombo month', () {
      // Dec 31 2025 18:50Z == Jan 1 2026 00:20+05:30 -> January 2026
      final DateTime newYearDinnerUtc = DateTime.utc(2025, 12, 31, 18, 50);
      expect(
        PeriodHelper.keyForUtc(newYearDinnerUtc, PeriodType.month),
        '2026-01',
      );
      expect(PeriodHelper.keyForUtc(newYearDinnerUtc, PeriodType.year), '2026');

      // Jun 30 2026 19:00Z == Jul 1 2026 00:30+05:30 -> July 2026
      final DateTime pickMeUtc = DateTime.utc(2026, 6, 30, 19, 0);
      expect(PeriodHelper.keyForUtc(pickMeUtc, PeriodType.month), '2026-07');
    });

    test('starts weeks on Monday and uses exclusive UTC end bounds', () {
      // Sunday 2026-04-05 18:00Z is Monday 2026-04-05 23:30+05:30?
      // Wait: 2026-04-05 is Sunday -> 18:00Z is Sunday 23:30+05:30 -> week 2026-03-30
      final DateTime sundayLateColombo = DateTime.utc(2026, 4, 5, 18, 0);
      final PeriodRange range = PeriodHelper.rangeFor(
        PeriodType.week,
        sundayLateColombo,
      );
      expect(range.key, '2026-03-30');
      expect(range.startUtc, DateTime.utc(2026, 3, 29, 18, 30));
      expect(range.endUtcExclusive, DateTime.utc(2026, 4, 5, 18, 30));

      // 30 minutes later: 2026-04-05 18:30Z == Monday 2026-04-06 00:00+05:30
      final DateTime mondayStartColombo = DateTime.utc(2026, 4, 5, 18, 30);
      expect(
        PeriodHelper.keyForUtc(mondayStartColombo, PeriodType.week),
        '2026-04-06',
      );
    });

    test('computes previousPeriod and lastNMonths accurately', () {
      final PeriodRange jan2026 = PeriodHelper.monthRange(2026, 1);
      final PeriodRange prev = PeriodHelper.previousPeriod(jan2026);
      expect(prev.key, '2025-12');
      expect(prev.endUtcExclusive, jan2026.startUtc);

      final List<PeriodRange> last6BeforeDec = PeriodHelper.lastNMonths(
        DateTime.utc(2026, 12, 2, 12, 0),
        6,
        includeReferenceMonth: false,
      );
      expect(last6BeforeDec.map((PeriodRange r) => r.key).toList(), <String>[
        '2026-06',
        '2026-07',
        '2026-08',
        '2026-09',
        '2026-10',
        '2026-11',
      ]);
    });

    test('AnalyticsReferenceDateProvider advances to 1st of next month when data ends on last day of month', () {
      final DateTime midMonth = DateTime.utc(2025, 12, 28, 6, 30);
      expect(
        AnalyticsReferenceDateProvider.referenceDateForLatestUtc(midMonth),
        midMonth,
      );

      final DateTime endOfDec = DateTime.utc(2025, 12, 31, 6, 30);
      expect(
        AnalyticsReferenceDateProvider.referenceDateForLatestUtc(endOfDec),
        DateTime.utc(2025, 12, 31, 18, 30),
      );
    });

    test(
      'AnalyticsReferenceDateProvider advances to 1st of next month when data ends on last day of month',
      () {
        final DateTime midMonth = DateTime.utc(2025, 12, 28, 6, 30);
        expect(
          AnalyticsReferenceDateProvider.referenceDateForLatestUtc(midMonth),
          midMonth,
        );

        final DateTime endOfDec = DateTime.utc(2025, 12, 31, 6, 30);
        expect(
          AnalyticsReferenceDateProvider.referenceDateForLatestUtc(endOfDec),
          DateTime.utc(2025, 12, 31, 18, 30),
        );
      },
    );
  });
}
