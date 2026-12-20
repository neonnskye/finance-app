/// Time period granularity used by the Analytics calculators.
enum PeriodType { week, month, year }

/// Immutable time range in both Asia/Colombo (`UTC+05:30`) wall-clock time and
/// UTC (`startUtc` inclusive, `endUtcExclusive` exclusive).
class PeriodRange {
  /// Creates an immutable [PeriodRange].
  const PeriodRange({
    required this.type,
    required this.key,
    required this.label,
    required this.startColombo,
    required this.endColomboExclusive,
    required this.startUtc,
    required this.endUtcExclusive,
  });

  /// Granularity of this range.
  final PeriodType type;

  /// Canonical key:
  /// - week: `'YYYY-MM-DD'` (Monday in Asia/Colombo)
  /// - month: `'YYYY-MM'`
  /// - year: `'YYYY'`
  final String key;

  /// Short human-readable label (for example, `'Oct'`, `'12 Oct'`, `'2026'`).
  final String label;

  /// Inclusive start represented as Colombo wall-clock fields (`isUtc == true`
  /// so host machine timezone never alters date arithmetic).
  final DateTime startColombo;

  /// Exclusive end represented as Colombo wall-clock fields.
  final DateTime endColomboExclusive;

  /// Inclusive UTC start timestamp.
  final DateTime startUtc;

  /// Exclusive UTC end timestamp.
  final DateTime endUtcExclusive;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is PeriodRange &&
            other.type == type &&
            other.key == key &&
            other.startUtc == startUtc &&
            other.endUtcExclusive == endUtcExclusive);
  }

  @override
  int get hashCode => Object.hash(type, key, startUtc, endUtcExclusive);
}

/// Pure-Dart timezone and calendar helpers pinned to Asia/Colombo (`UTC+05:30`)
/// with Monday as the start of every week.
///
/// Never relies on the host machine's local timezone.
abstract final class PeriodHelper {
  /// Fixed Asia/Colombo offset (`UTC+05:30`; Sri Lanka observes no DST).
  static const Duration colomboOffset = Duration(hours: 5, minutes: 30);

  static const List<String> _monthShortNames = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Converts a UTC [DateTime] into Colombo wall-clock fields stored inside a
  /// UTC [DateTime] container so host timezone never affects `.year`/`.month`/
  /// `.day`/`.weekday`.
  static DateTime toColomboWall(DateTime utc) {
    return utc.toUtc().add(colomboOffset);
  }

  /// Converts a Colombo wall-clock [DateTime] back to a true UTC [DateTime].
  static DateTime colomboWallToUtc(DateTime colomboWall) {
    return DateTime.utc(
      colomboWall.year,
      colomboWall.month,
      colomboWall.day,
      colomboWall.hour,
      colomboWall.minute,
      colomboWall.second,
      colomboWall.millisecond,
      colomboWall.microsecond,
    ).subtract(colomboOffset);
  }

  /// Returns the [PeriodRange] containing [referenceUtc] for [type].
  static PeriodRange rangeFor(PeriodType type, DateTime referenceUtc) {
    final DateTime wall = toColomboWall(referenceUtc);
    return switch (type) {
      PeriodType.week => _weekRangeFromWall(wall),
      PeriodType.month => _monthRangeFromYearMonth(wall.year, wall.month),
      PeriodType.year => _yearRangeFromYear(wall.year),
    };
  }

  /// Returns the [PeriodRange] for a specific Colombo month (`year`, `month`).
  static PeriodRange monthRange(int year, int month) {
    return _monthRangeFromYearMonth(year, month);
  }

  /// Returns the [PeriodRange] for a specific Colombo year.
  static PeriodRange yearRange(int year) {
    return _yearRangeFromYear(year);
  }

  /// Returns the [PeriodRange] for a specific Colombo Monday (`YYYY-MM-DD`).
  static PeriodRange weekRangeFromMonday(int year, int month, int day) {
    final DateTime monday = DateTime.utc(year, month, day);
    return _weekRangeFromWall(monday);
  }

  /// Returns the [PeriodRange] immediately preceding [range].
  static PeriodRange previousPeriod(PeriodRange range) {
    return switch (range.type) {
      PeriodType.week => _weekRangeFromWall(
        DateTime.utc(
          range.startColombo.year,
          range.startColombo.month,
          range.startColombo.day - 7,
        ),
      ),
      PeriodType.month => _monthRangeFromYearMonth(
        range.startColombo.year,
        range.startColombo.month - 1,
      ),
      PeriodType.year => _yearRangeFromYear(range.startColombo.year - 1),
    };
  }

  /// Returns the last [count] months in chronological order.
  ///
  /// When [includeReferenceMonth] is `true`, ends on the Colombo month of
  /// [referenceUtc]; when `false`, ends on the full month before [referenceUtc].
  static List<PeriodRange> lastNMonths(
    DateTime referenceUtc,
    int count, {
    bool includeReferenceMonth = true,
  }) {
    if (count <= 0) {
      return const [];
    }
    final DateTime wall = toColomboWall(referenceUtc);
    final int endOffset = includeReferenceMonth ? 0 : 1;
    final List<PeriodRange> result = [];
    for (int i = count - 1 + endOffset; i >= endOffset; i--) {
      result.add(_monthRangeFromYearMonth(wall.year, wall.month - i));
    }
    return List.unmodifiable(result);
  }

  /// Returns the last [count] periods of [type] ending at [referenceUtc] in
  /// chronological order.
  static List<PeriodRange> lastNPeriods(
    PeriodType type,
    DateTime referenceUtc,
    int count,
  ) {
    if (count <= 0) {
      return const [];
    }
    final PeriodRange current = rangeFor(type, referenceUtc);
    final List<PeriodRange> reversed = <PeriodRange>[current];
    PeriodRange cursor = current;
    for (int i = 1; i < count; i++) {
      cursor = previousPeriod(cursor);
      reversed.add(cursor);
    }
    return List.unmodifiable(reversed.reversed);
  }

  /// Computes the canonical period key (`'YYYY-MM-DD'`, `'YYYY-MM'`, or
  /// `'YYYY'`) for [utc] under [type] in Asia/Colombo time.
  static String keyForUtc(DateTime utc, PeriodType type) {
    return rangeFor(type, utc).key;
  }

  /// Formats a short axis label for a canonical [key] and [type].
  static String labelForKey(String key, PeriodType type) {
    switch (type) {
      case PeriodType.year:
        return key;
      case PeriodType.month:
        final List<String> parts = key.split('-');
        final int month = int.parse(parts[1]);
        return _monthShortNames[month - 1];
      case PeriodType.week:
        final List<String> parts = key.split('-');
        final int month = int.parse(parts[1]);
        final int day = int.parse(parts[2]);
        return '$day ${_monthShortNames[month - 1]}';
    }
  }

  /// Parses a `'YYYY-MM'` month key into its [PeriodRange].
  static PeriodRange parseMonthKey(String monthKey) {
    final List<String> parts = monthKey.split('-');
    return _monthRangeFromYearMonth(int.parse(parts[0]), int.parse(parts[1]));
  }

  static PeriodRange _weekRangeFromWall(DateTime wall) {
    final int daysSinceMonday = wall.weekday - DateTime.monday;
    final DateTime start = DateTime.utc(
      wall.year,
      wall.month,
      wall.day - daysSinceMonday,
    );
    final DateTime endExclusive = DateTime.utc(
      start.year,
      start.month,
      start.day + 7,
    );
    final String key =
        '${start.year.toString().padLeft(4, '0')}-'
        '${start.month.toString().padLeft(2, '0')}-'
        '${start.day.toString().padLeft(2, '0')}';
    final String label = '${start.day} ${_monthShortNames[start.month - 1]}';
    return PeriodRange(
      type: PeriodType.week,
      key: key,
      label: label,
      startColombo: start,
      endColomboExclusive: endExclusive,
      startUtc: colomboWallToUtc(start),
      endUtcExclusive: colomboWallToUtc(endExclusive),
    );
  }

  static PeriodRange _monthRangeFromYearMonth(int year, int month) {
    final DateTime start = DateTime.utc(year, month, 1);
    final DateTime endExclusive = DateTime.utc(start.year, start.month + 1, 1);
    final String key =
        '${start.year.toString().padLeft(4, '0')}-'
        '${start.month.toString().padLeft(2, '0')}';
    final String label = _monthShortNames[start.month - 1];
    return PeriodRange(
      type: PeriodType.month,
      key: key,
      label: label,
      startColombo: start,
      endColomboExclusive: endExclusive,
      startUtc: colomboWallToUtc(start),
      endUtcExclusive: colomboWallToUtc(endExclusive),
    );
  }

  static PeriodRange _yearRangeFromYear(int year) {
    final DateTime start = DateTime.utc(year, 1, 1);
    final DateTime endExclusive = DateTime.utc(year + 1, 1, 1);
    final String key = start.year.toString().padLeft(4, '0');
    return PeriodRange(
      type: PeriodType.year,
      key: key,
      label: key,
      startColombo: start,
      endColomboExclusive: endExclusive,
      startUtc: colomboWallToUtc(start),
      endUtcExclusive: colomboWallToUtc(endExclusive),
    );
  }
}
