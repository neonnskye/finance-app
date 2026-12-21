import 'dart:typed_data';

import '../../data/models/account_model.dart';
import '../anomaly_detector.dart';
import '../goal_savings_calculator.dart';
import '../grouping_calculator.dart';
import '../period.dart';
import '../prediction_calculator.dart';
import '../summary_calculator.dart';

/// Preferred chart style for exported visual reports.
///
/// Defaults to [ReportChartPreference.bar] until Analytics Customization lets
/// the user persist a preferred chart type.
enum ReportChartPreference { bar, line, donut }

/// Supported downloadable report formats.
enum ReportExportFormat {
  pdf(
    extension: 'pdf',
    mimeType: 'application/pdf',
    label: 'PDF Report',
    subtitle: 'Charts & Insights',
  ),
  xlsx(
    extension: 'xlsx',
    mimeType:
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    label: 'Excel (.XLSX)',
    subtitle: 'Sheets & Ledger',
  ),
  json(
    extension: 'json',
    mimeType: 'application/json',
    label: 'JSON Data',
    subtitle: 'Structured Data',
  );

  const ReportExportFormat({
    required this.extension,
    required this.mimeType,
    required this.label,
    required this.subtitle,
  });

  /// File extension without leading dot (`pdf`, `xlsx`, `json`).
  final String extension;

  /// Standard MIME type for saving and OS sharing.
  final String mimeType;

  /// Human-readable display title.
  final String label;

  /// Concise description displayed in the format selector.
  final String subtitle;
}

/// Selectable Analytics report modules that can be included in an export.
enum ReportSection {
  overview(
    id: 'overview',
    title: 'Financial Overview',
    subtitle: 'Summary & cashflow trend',
  ),
  transactions(
    id: 'transactions',
    title: 'Transaction History',
    subtitle: 'Full chronological ledger',
  ),
  income(
    id: 'income',
    title: 'Income Analysis',
    subtitle: 'Trend & income streams',
  ),
  expenses(
    id: 'expenses',
    title: 'Expenses Analysis',
    subtitle: 'Trend & category spend',
  ),
  goalSavings(
    id: 'goal_savings',
    title: 'Goal Savings Analysis',
    subtitle: 'Savings progress & targets',
  ),
  expensePrediction(
    id: 'expense_prediction',
    title: 'Expenses Prediction',
    subtitle: 'Forecast & 90% range',
  ),
  spendingAnomalies(
    id: 'spending_anomalies',
    title: 'Spending Anomaly Analysis',
    subtitle: 'MAD spikes & flagged rows',
  );

  const ReportSection({
    required this.id,
    required this.title,
    required this.subtitle,
  });

  /// Stable JSON key identifier.
  final String id;

  /// Human-readable title shown in UI and reports.
  final String title;

  /// Concise subtitle shown in the section picker.
  final String subtitle;

  /// Default set containing all supported Analytics report sections.
  static const Set<ReportSection> all = <ReportSection>{
    ReportSection.overview,
    ReportSection.transactions,
    ReportSection.income,
    ReportSection.expenses,
    ReportSection.goalSavings,
    ReportSection.expensePrediction,
    ReportSection.spendingAnomalies,
  };
}

/// User-selected export options controlling format, period window, account
/// scope, and included report sections.
class ReportExportConfig {
  /// Creates an immutable [ReportExportConfig].
  const ReportExportConfig({
    required this.format,
    required this.periodType,
    required this.referenceDateUtc,
    this.seriesLength = 6,
    this.accountId,
    this.currencyCode = 'LKR',
    this.sections = ReportSection.all,
    this.chartPreference = ReportChartPreference.bar,
    this.subChartPreference,
  });

  /// Target file format (`pdf`, `xlsx`, or `json`).
  final ReportExportFormat format;

  /// Granularity of the reporting window (`week`, `month`, or `year`).
  final PeriodType periodType;

  /// Anchor UTC timestamp determining the latest period in the report window.
  final DateTime referenceDateUtc;

  /// Number of periods included in the trend window (default `6`).
  final int seriesLength;

  /// Optional account ID filter (`null` includes all accounts).
  final String? accountId;

  /// Display currency code (`LKR`).
  final String currencyCode;

  /// Selected report modules to include (must be non-empty when exporting).
  final Set<ReportSection> sections;

  /// Preferred chart style used when rendering PDF report visuals (Overview).
  final ReportChartPreference chartPreference;

  /// Optional preferred chart style for sub-dashboard report pages (Income,
  /// Expenses, Goal Savings, Prediction, Anomalies). Falls back to
  /// [chartPreference] when `null`.
  final ReportChartPreference? subChartPreference;

  /// Returns a modified copy of this configuration.
  ReportExportConfig copyWith({
    ReportExportFormat? format,
    PeriodType? periodType,
    DateTime? referenceDateUtc,
    int? seriesLength,
    String? accountId,
    bool clearAccountId = false,
    String? currencyCode,
    Set<ReportSection>? sections,
    ReportChartPreference? chartPreference,
  }) {
    return ReportExportConfig(
      format: format ?? this.format,
      periodType: periodType ?? this.periodType,
      referenceDateUtc: referenceDateUtc ?? this.referenceDateUtc,
      seriesLength: seriesLength ?? this.seriesLength,
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      currencyCode: currencyCode ?? this.currencyCode,
      sections: sections ?? this.sections,
      chartPreference: chartPreference ?? this.chartPreference,
    );
  }
}

/// Normalized transaction row exported in the Transaction History section.
///
/// Mirrors the columns shown on the Transaction History screen while keeping
/// exact integer minor units (`amountMinor`) and UTC timestamps.
class ReportTransactionItem {
  /// Creates an immutable [ReportTransactionItem].
  const ReportTransactionItem({
    required this.id,
    required this.occurredAtUtc,
    required this.isCredit,
    required this.description,
    required this.categoryName,
    required this.accountId,
    required this.accountName,
    required this.amountMinor,
    this.note,
  });

  /// Unique transaction identifier.
  final String id;

  /// UTC timestamp when the transaction occurred.
  final DateTime occurredAtUtc;

  /// `true` for income/credit, `false` for expense/debit.
  final bool isCredit;

  /// Merchant or description shown in Transaction History.
  final String description;

  /// Human-formatted category or income method name.
  final String categoryName;

  /// Account identifier.
  final String accountId;

  /// Account display name resolved from `AppDatabase` accounts.
  final String accountName;

  /// Positive monetary amount in integer minor units (cents).
  final int amountMinor;

  /// Optional note or bank name.
  final String? note;

  /// Direction label (`Income` or `Expense`).
  String get typeLabel => isCredit ? 'Income' : 'Expense';

  /// Signed integer cents (`+amountMinor` for income, `-amountMinor` for
  /// expense).
  int get signedAmountMinor => isCredit ? amountMinor : -amountMinor;
}

/// Complete, pre-computed snapshot of all Analytics & Transaction History data
/// ready to be rendered into PDF, XLSX, or JSON.
class AnalyticsReportSnapshot {
  /// Creates an immutable [AnalyticsReportSnapshot].
  const AnalyticsReportSnapshot({
    required this.generatedAtUtc,
    required this.currencyCode,
    required this.periodType,
    required this.periodLabel,
    required this.windowRangeLabel,
    required this.activePeriodKey,
    required this.rangeStartUtc,
    required this.rangeEndUtcExclusive,
    required this.accountId,
    required this.accountLabel,
    required this.availableAccounts,
    required this.includedSections,
    required this.windowSummary,
    required this.activePeriodSummary,
    required this.periodSeries,
    required this.incomeByMethod,
    required this.expensesByCategory,
    required this.goalProgress,
    required this.predictionReport,
    required this.predictionPast5Months,
    required this.anomalies,
    required this.transactions,
    this.categoryColors = const <String, String>{},
    this.chartPreference = ReportChartPreference.bar,
    this.subChartPreference,
  });

  /// UTC timestamp when this report snapshot was generated.
  final DateTime generatedAtUtc;

  /// Display currency code (for example, `'LKR'`).
  final String currencyCode;

  /// Selected period granularity (`week`, `month`, or `year`).
  final PeriodType periodType;

  /// Human-readable active period label (for example, `'December 2026'`).
  final String periodLabel;

  /// Human-readable window span (for example, `'Jul 2026 – Dec 2026'`).
  final String windowRangeLabel;

  /// Canonical period key for the anchor period (`'YYYY-MM'`, `'YYYY-MM-DD'`,
  /// or `'YYYY'`).
  final String activePeriodKey;

  /// Inclusive UTC start of the reporting window.
  final DateTime rangeStartUtc;

  /// Exclusive UTC end of the reporting window.
  final DateTime rangeEndUtcExclusive;

  /// Selected account ID, or `null` for all accounts.
  final String? accountId;

  /// Human-readable account scope (`'All Accounts'` or account name).
  final String accountLabel;

  /// All available accounts discovered in the data source.
  final List<AccountModel> availableAccounts;

  /// Ordered set of sections requested by the user.
  final Set<ReportSection> includedSections;

  /// Aggregated totals across the entire reporting window (integer cents).
  final PeriodSummary windowSummary;

  /// Totals for the single active anchor period (integer cents).
  final PeriodSummary activePeriodSummary;

  /// Chronological period series covering the reporting window.
  final List<PeriodGroupedSummary> periodSeries;

  /// Income totals grouped by method/category across the reporting window.
  final List<IncomeMethodTotal> incomeByMethod;

  /// Expense totals grouped by category (excluding `goal_savings`) across the
  /// reporting window.
  final List<CategoryTotal> expensesByCategory;

  /// Savings goal progress rows.
  final List<GoalProgress> goalProgress;

  /// Latest Phase 2 finalized expense forecast + Phase 1 Monte Carlo 90% range.
  final PredictionReport? predictionReport;

  /// Last 5 completed months strictly prior to [predictionReport]'s target
  /// month.
  final List<PeriodGroupedSummary> predictionPast5Months;

  /// Rolling-window Modified Z-Score (MAD) anomalies detected for [periodType]
  /// within the reporting window.
  final List<SpendingAnomaly> anomalies;

  /// Chronological transaction ledger (newest first) within the reporting
  /// window and account scope.
  final List<ReportTransactionItem> transactions;

  /// Map of lowercase category ID / name to hex color string (for example,
  /// `'groceries': '#95EE22'`) loaded from `category_entries`.
  final Map<String, String> categoryColors;

  /// Preferred chart style for rendered visual reports (Overview).
  final ReportChartPreference chartPreference;

  /// Optional preferred chart style for sub-dashboard trend visuals.
  final ReportChartPreference? subChartPreference;

  /// Effective chart style for sub-dashboard report pages (defaults to
  /// [chartPreference] when [subChartPreference] is omitted).
  ReportChartPreference get effectiveSubChartPreference =>
      subChartPreference ?? chartPreference;

  /// Looks up the user/database hex color for [categoryKey], or `null` if not
  /// explicitly configured.
  String? colorHexForCategory(String categoryKey) {
    final String normalized = categoryKey.trim().toLowerCase();
    return categoryColors[normalized];
  }

  /// Total anomalous spend across [anomalies] (integer cents).
  int get totalAnomalyAmountMinor => anomalies.fold<int>(
    0,
    (int sum, SpendingAnomaly item) => sum + item.displayAmount,
  );

  /// Total credits across [transactions] (integer cents).
  int get transactionsCreditTotalMinor => transactions.fold<int>(
    0,
    (int sum, ReportTransactionItem item) =>
        item.isCredit ? sum + item.amountMinor : sum,
  );

  /// Total debits across [transactions] (integer cents).
  int get transactionsDebitTotalMinor => transactions.fold<int>(
    0,
    (int sum, ReportTransactionItem item) =>
        item.isCredit ? sum : sum + item.amountMinor,
  );

  /// Whether a specific [section] is enabled in this snapshot.
  bool includes(ReportSection section) => includedSections.contains(section);
}

/// In-memory generated report payload ready for saving or sharing.
class GeneratedReportFile {
  /// Creates an immutable [GeneratedReportFile].
  const GeneratedReportFile({
    required this.fileName,
    required this.mimeType,
    required this.format,
    required this.bytes,
    required this.snapshot,
  });

  /// Sanitized file name including extension.
  final String fileName;

  /// MIME type of [bytes].
  final String mimeType;

  /// Format of this generated report.
  final ReportExportFormat format;

  /// Raw file contents.
  final Uint8List bytes;

  /// Underlying analytics snapshot used to produce [bytes].
  final AnalyticsReportSnapshot snapshot;

  /// Formatted file size (for example, `'48.2 KB'`).
  String get formattedSize {
    final int count = bytes.length;
    if (count < 1024) {
      return '$count B';
    }
    if (count < 1024 * 1024) {
      return '${(count / 1024.0).toStringAsFixed(1)} KB';
    }
    return '${(count / (1024.0 * 1024.0)).toStringAsFixed(2)} MB';
  }
}

/// Outcome returned after saving or triggering a download of a report.
class SavedReportResult {
  /// Creates an immutable [SavedReportResult].
  const SavedReportResult({
    required this.fileName,
    required this.locationLabel,
    required this.byteLength,
    required this.format,
    this.filePath,
  });

  /// Saved file name.
  final String fileName;

  /// Human-friendly location description (full path on desktop/mobile, or
  /// browser download notice on web).
  final String locationLabel;

  /// Number of bytes written.
  final int byteLength;

  /// Export format.
  final ReportExportFormat format;

  /// Local filesystem path when written to disk, or `null` on web.
  final String? filePath;
}
