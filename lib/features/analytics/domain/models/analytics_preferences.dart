import '../export/report_export_models.dart';
import '../period.dart';

/// User-selectable visualization chart style shared across Analytics dashboards
/// and exported PDF reports.
enum AnalyticsChartStyle {
  bar(id: 'bar', label: 'Bar Graph'),
  line(id: 'line', label: 'Line Trend'),
  dotPlot(id: 'dot_plot', label: 'Dot Plot');

  const AnalyticsChartStyle({required this.id, required this.label});

  /// Canonical storage key persisted in SQLite (`'bar'`, `'line'`,
  /// `'dot_plot'`).
  final String id;

  /// Human-readable display label.
  final String label;

  /// Maps this UI chart preference to the PDF report [ReportChartPreference].
  ReportChartPreference toReportChartPreference() {
    return switch (this) {
      AnalyticsChartStyle.bar => ReportChartPreference.bar,
      AnalyticsChartStyle.line => ReportChartPreference.line,
      AnalyticsChartStyle.dotPlot => ReportChartPreference.dotPlot,
    };
  }

  /// Parses [raw] into an [AnalyticsChartStyle], falling back to [fallback].
  ///
  /// Accepts legacy `'donut'`, `'pie'`, and `'dot'` keys so previously saved
  /// SQLite preference rows migrate seamlessly to [AnalyticsChartStyle.dotPlot].
  static AnalyticsChartStyle fromId(
    String? raw, {
    AnalyticsChartStyle fallback = AnalyticsChartStyle.bar,
  }) {
    final String normalized = raw?.trim().toLowerCase() ?? '';
    if (normalized == 'donut' ||
        normalized == 'pie' ||
        normalized == 'dot' ||
        normalized == 'dot_plot') {
      return AnalyticsChartStyle.dotPlot;
    }
    for (final AnalyticsChartStyle style in AnalyticsChartStyle.values) {
      if (style.id == normalized) {
        return style;
      }
    }
    return fallback;
  }
}

/// Configurable graphs that users can pin and reorder on the Main Financial
/// Analytics Dashboard.
///
/// Navigation rows (Breakdown: Income / Expenses / Goal Savings, and Insights
/// & Tools: Expenses Prediction / Anomaly Detection / Export Reports) always
/// stay available to every user; this layout strictly controls which graphs
/// appear on the main dashboard.
enum DashboardWidgetId {
  cashflowTrend(
    id: 'cashflow_trend',
    title: 'Income vs Expenses',
    subtitle: 'Main cashflow trend graph',
  ),
  incomeGraph(
    id: 'income_graph',
    title: 'Income Trend',
    subtitle: 'Income Analytics main graph',
  ),
  expensesGraph(
    id: 'expenses_graph',
    title: 'Expenses Trend',
    subtitle: 'Expense Analytics main graph',
  ),
  goalsGraph(
    id: 'goals_graph',
    title: 'Goal Savings Trend',
    subtitle: 'Goal Savings main graph',
  ),
  predictionGraph(
    id: 'prediction_graph',
    title: 'Expenses Prediction',
    subtitle: 'Next-month forecast graph',
  ),
  anomalyGraph(
    id: 'anomaly_graph',
    title: 'Anomaly Detection',
    subtitle: 'Spending anomalies graph',
  );

  const DashboardWidgetId({
    required this.id,
    required this.title,
    required this.subtitle,
  });

  /// Stable JSON/SQLite identifier.
  final String id;

  /// Display title shown in Dashboard Layout.
  final String title;

  /// Concise subtitle shown in Dashboard Layout.
  final String subtitle;

  /// Default pinned graph(s) on the Main Analytics Dashboard.
  static const List<DashboardWidgetId> defaultOrder = <DashboardWidgetId>[
    DashboardWidgetId.cashflowTrend,
  ];

  /// All available graphs that users can pin onto the Main Analytics Dashboard.
  static const List<DashboardWidgetId> allAvailable = DashboardWidgetId.values;

  /// Looks up a [DashboardWidgetId] by its storage [id], or `null`.
  static DashboardWidgetId? tryFromId(String raw) {
    final String normalized = raw.trim().toLowerCase();
    for (final DashboardWidgetId item in DashboardWidgetId.values) {
      if (item.id == normalized) {
        return item;
      }
    }
    return null;
  }
}

/// Immutable user preferences for FinPulse Analytics dashboards and reports.
///
/// Persisted locally in Drift SQLite with a UUID v4 [id] primary key and UTC
/// timestamps ([createdAtUtc], [updatedAtUtc]).
class AnalyticsPreferences {
  /// Creates an immutable [AnalyticsPreferences].
  const AnalyticsPreferences({
    required this.id,
    required this.mainChartStyle,
    required this.defaultPeriod,
    required this.subOverallChartStyle,
    required this.subCategoryChartStyle,
    required this.visibleWidgets,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.dailyReminderEnabled = false,
    this.dailyReminderHour = 20,
    this.dailyReminderMinute = 0,
  });

  /// Default preferences before the user customizes anything.
  factory AnalyticsPreferences.defaults({
    required String id,
    DateTime? nowUtc,
  }) {
    final DateTime timestamp = (nowUtc ?? DateTime.now()).toUtc();
    return AnalyticsPreferences(
      id: id,
      mainChartStyle: AnalyticsChartStyle.bar,
      defaultPeriod: PeriodType.month,
      subOverallChartStyle: AnalyticsChartStyle.line,
      subCategoryChartStyle: AnalyticsChartStyle.bar,
      visibleWidgets: DashboardWidgetId.defaultOrder,
      dailyReminderEnabled: false,
      dailyReminderHour: 20,
      dailyReminderMinute: 0,
      createdAtUtc: timestamp,
      updatedAtUtc: timestamp,
    );
  }

  /// UUID v4 primary key.
  final String id;

  /// Preferred chart style for the Main Analytics Dashboard & PDF reports.
  final AnalyticsChartStyle mainChartStyle;

  /// Default reporting period granularity (`week`, `month`, or `year`).
  final PeriodType defaultPeriod;

  /// Preferred chart style for Sub-Dashboard top Overall Trend cards.
  final AnalyticsChartStyle subOverallChartStyle;

  /// Preferred chart style for Sub-Dashboard Category Breakdown cards.
  final AnalyticsChartStyle subCategoryChartStyle;

  /// Ordered list of active/pinned widgets on the Main Analytics Dashboard.
  final List<DashboardWidgetId> visibleWidgets;

  /// Whether the daily transaction log reminder notification is active.
  final bool dailyReminderEnabled;

  /// Hour of day (`0`–`23`) in local time when the daily reminder fires.
  final int dailyReminderHour;

  /// Minute of hour (`0`–`59`) when the daily reminder fires.
  final int dailyReminderMinute;

  /// UTC timestamp when this preference record was created.
  final DateTime createdAtUtc;

  /// UTC timestamp when this preference record was last updated.
  final DateTime updatedAtUtc;

  /// Formatted 12-hour display string for the configured reminder time
  /// (e.g. `8:00 PM`, `12:05 AM`).
  String get formattedDailyReminderTime =>
      formatReminderTime(dailyReminderHour, dailyReminderMinute);

  /// Formats [hour] (`0`–`23`) and [minute] (`0`–`59`) in 12-hour `h:mm AM/PM`
  /// format.
  static String formatReminderTime(int hour, int minute) {
    final int safeHour = hour.clamp(0, 23);
    final int safeMinute = minute.clamp(0, 59);
    final String meridiem = safeHour >= 12 ? 'PM' : 'AM';
    final int hour12 = safeHour % 12 == 0 ? 12 : safeHour % 12;
    final String minutePadded = safeMinute.toString().padLeft(2, '0');
    return '$hour12:$minutePadded $meridiem';
  }

  /// Whether [widgetId] is currently visible on the Main Analytics Dashboard.
  bool isWidgetVisible(DashboardWidgetId widgetId) =>
      visibleWidgets.contains(widgetId);

  /// Hidden graphs available to pin onto the Main Analytics Dashboard.
  List<DashboardWidgetId> get hiddenWidgets => DashboardWidgetId.allAvailable
      .where((DashboardWidgetId id) => !visibleWidgets.contains(id))
      .toList(growable: false);

  /// Returns a modified copy of this [AnalyticsPreferences].
  AnalyticsPreferences copyWith({
    String? id,
    AnalyticsChartStyle? mainChartStyle,
    PeriodType? defaultPeriod,
    AnalyticsChartStyle? subOverallChartStyle,
    AnalyticsChartStyle? subCategoryChartStyle,
    List<DashboardWidgetId>? visibleWidgets,
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    DateTime? createdAtUtc,
    DateTime? updatedAtUtc,
  }) {
    return AnalyticsPreferences(
      id: id ?? this.id,
      mainChartStyle: mainChartStyle ?? this.mainChartStyle,
      defaultPeriod: defaultPeriod ?? this.defaultPeriod,
      subOverallChartStyle: subOverallChartStyle ?? this.subOverallChartStyle,
      subCategoryChartStyle:
          subCategoryChartStyle ?? this.subCategoryChartStyle,
      visibleWidgets: visibleWidgets ?? this.visibleWidgets,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
      createdAtUtc: createdAtUtc ?? this.createdAtUtc,
      updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    );
  }
}
