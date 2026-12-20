import 'package:intl/intl.dart';

import '../models/analytics_period.dart';

/// Builds local-time period buckets and converts UTC timestamps into local
/// bucket keys.
class AnalyticsPeriodService {
  /// Creates an [AnalyticsPeriodService].
  ///
  /// Supply [toLocal] in tests to pin local timezone behavior deterministically.
  const AnalyticsPeriodService({
    this.weekStartDay = DateTime.monday,
    this.toLocal,
  });

  /// ISO weekday starting each week (`DateTime.monday` or `DateTime.sunday`).
  final int weekStartDay;

  /// Optional UTC-to-local converter; defaults to `DateTime.toLocal()`.
  final DateTime Function(int utcMs)? toLocal;

  static final DateFormat _monthShortFormat = DateFormat('MMM', 'en_US');
  static final DateFormat _dayMonthShortFormat = DateFormat('d MMM', 'en_US');

  /// Converts UTC epoch milliseconds to a local [DateTime].
  DateTime convertUtcMsToLocal(int utcMs) {
    final DateTime Function(int utcMs)? customConverter = toLocal;
    if (customConverter != null) {
      return customConverter(utcMs);
    }
    return DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).toLocal();
  }

  /// Generates [bucketCount] chronological buckets ending at [referenceLocal].
  List<AnalyticsPeriodBucket> buildBuckets({
    required AnalyticsPeriod period,
    required DateTime referenceLocal,
    int bucketCount = 6,
  }) {
    final int safeCount = bucketCount < 1 ? 1 : bucketCount;
    final List<AnalyticsPeriodBucket> buckets = [];

    for (int i = safeCount - 1; i >= 0; i--) {
      final bool isCurrent = i == 0;
      buckets.add(switch (period) {
        AnalyticsPeriod.weekly => _buildWeekBucket(
          referenceLocal: referenceLocal,
          weeksBack: i,
          isCurrent: isCurrent,
        ),
        AnalyticsPeriod.monthly => _buildMonthBucket(
          referenceLocal: referenceLocal,
          monthsBack: i,
          isCurrent: isCurrent,
        ),
        AnalyticsPeriod.yearly => _buildYearBucket(
          referenceLocal: referenceLocal,
          yearsBack: i,
          isCurrent: isCurrent,
        ),
      });
    }

    return List.unmodifiable(buckets);
  }

  /// Resolves the bucket key for [utcMs] under [period].
  String bucketKeyForUtcMs({
    required int utcMs,
    required AnalyticsPeriod period,
  }) {
    final DateTime local = convertUtcMsToLocal(utcMs);
    return switch (period) {
      AnalyticsPeriod.weekly => _weekKey(_startOfWeek(local)),
      AnalyticsPeriod.monthly => _monthKey(local.year, local.month),
      AnalyticsPeriod.yearly => '${local.year}',
    };
  }

  /// Formats a human-readable header range from [buckets] (for example,
  /// `'May – Oct'`), or returns an empty string when [buckets] is empty.
  String formatBucketRangeLabel(List<AnalyticsPeriodBucket> buckets) {
    if (buckets.isEmpty) {
      return '';
    }
    if (buckets.length == 1) {
      return buckets.first.label;
    }
    return '${buckets.first.label} – ${buckets.last.label}';
  }

  /// Formats the header pill badge (for example, `'Monthly : 2026'`).
  String formatPeriodBadge({
    required AnalyticsPeriod period,
    required DateTime referenceLocal,
  }) {
    return '${period.label} : ${referenceLocal.year}';
  }

  AnalyticsPeriodBucket _buildWeekBucket({
    required DateTime referenceLocal,
    required int weeksBack,
    required bool isCurrent,
  }) {
    final DateTime currentWeekStart = _startOfWeek(referenceLocal);
    final DateTime start = DateTime(
      currentWeekStart.year,
      currentWeekStart.month,
      currentWeekStart.day - (weeksBack * 7),
    );
    final DateTime end = DateTime(
      start.year,
      start.month,
      start.day + 6,
      23,
      59,
      59,
      999,
    );
    return AnalyticsPeriodBucket(
      key: _weekKey(start),
      label: _dayMonthShortFormat.format(start),
      startLocal: start,
      endLocal: end,
      isCurrent: isCurrent,
    );
  }

  AnalyticsPeriodBucket _buildMonthBucket({
    required DateTime referenceLocal,
    required int monthsBack,
    required bool isCurrent,
  }) {
    final DateTime start = DateTime(
      referenceLocal.year,
      referenceLocal.month - monthsBack,
      1,
    );
    final DateTime end = DateTime(
      start.year,
      start.month + 1,
      0,
      23,
      59,
      59,
      999,
    );
    return AnalyticsPeriodBucket(
      key: _monthKey(start.year, start.month),
      label: _monthShortFormat.format(start),
      startLocal: start,
      endLocal: end,
      isCurrent: isCurrent,
    );
  }

  AnalyticsPeriodBucket _buildYearBucket({
    required DateTime referenceLocal,
    required int yearsBack,
    required bool isCurrent,
  }) {
    final int year = referenceLocal.year - yearsBack;
    final DateTime start = DateTime(year, 1, 1);
    final DateTime end = DateTime(year, 12, 31, 23, 59, 59, 999);
    return AnalyticsPeriodBucket(
      key: '$year',
      label: '$year',
      startLocal: start,
      endLocal: end,
      isCurrent: isCurrent,
    );
  }

  DateTime _startOfWeek(DateTime local) {
    final int daysBack = (local.weekday - weekStartDay + 7) % 7;
    return DateTime(local.year, local.month, local.day - daysBack);
  }

  static String _monthKey(int year, int month) {
    final String monthPadded = month.toString().padLeft(2, '0');
    return '$year-$monthPadded';
  }

  static String _weekKey(DateTime weekStart) {
    final String monthPadded = weekStart.month.toString().padLeft(2, '0');
    final String dayPadded = weekStart.day.toString().padLeft(2, '0');
    return 'W-${weekStart.year}-$monthPadded-$dayPadded';
  }
}
