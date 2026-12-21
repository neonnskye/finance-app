import '../../data/models/account_model.dart';
import '../../data/models/analytics_category_names.dart';
import '../../data/models/category_model.dart';
import '../../data/models/expense_entry.dart';
import '../../data/models/goal_model.dart';
import '../../data/models/income_entry.dart';
import '../../data/repositories/analytics_repository.dart';
import '../anomaly_detector.dart';
import '../goal_savings_calculator.dart';
import '../grouping_calculator.dart';
import '../period.dart';
import '../prediction_calculator.dart';
import '../summary_calculator.dart';
import 'report_export_models.dart';

/// Aggregates live data from [AnalyticsRepository] and its underlying
/// [AnalyticsDataSource] into a self-contained [AnalyticsReportSnapshot].
///
/// Reuses the exact same pure-Dart domain calculators as the Analytics screens
/// (`SummaryCalculator`, `GroupingCalculator`, `GoalSavingsCalculator`,
/// `SimulationPredictionCalculator`, `ShrunkLinearRegressionCalculator`, and
/// `AnomalyDetector`) while supporting optional single-account filtering.
class AnalyticsReportBuilder {
  /// Creates an [AnalyticsReportBuilder].
  const AnalyticsReportBuilder({required this.repository, this.clock});

  /// Analytics repository backing the live data source and calculators.
  final AnalyticsRepository repository;

  /// Optional clock for deterministic `generatedAtUtc` timestamps in tests.
  final DateTime Function()? clock;

  static const List<String> _fullMonthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _shortMonthNames = <String>[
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

  /// Builds a complete [AnalyticsReportSnapshot] for [config].
  Future<AnalyticsReportSnapshot> build(ReportExportConfig config) async {
    final DateTime generatedAtUtc = (clock?.call() ?? DateTime.now()).toUtc();
    final DateTime anchorUtc = config.referenceDateUtc.toUtc();
    final int safeSeriesLength = config.seriesLength < 1
        ? 1
        : config.seriesLength;

    final List<PeriodRange> ranges = PeriodHelper.lastNPeriods(
      config.periodType,
      anchorUtc,
      safeSeriesLength,
    );
    final PeriodRange activeRange = ranges.last;
    final DateTime windowStartUtc = ranges.first.startUtc;
    final DateTime windowEndUtc = ranges.last.endUtcExclusive;

    final List<AccountModel> accounts = await repository.dataSource
        .getAccounts();
    final List<CategoryModel> categories = await repository.dataSource
        .getCategories();
    final List<GoalModel> goals = await repository.dataSource.getGoals();

    final Map<String, String> accountNameById = <String, String>{
      for (final AccountModel a in accounts) a.id: a.name,
    };
    final Map<String, String> categoryNameById = <String, String>{
      for (final CategoryModel c in categories) c.id: c.name,
    };
    final Map<String, String> categoryColors = <String, String>{};
    for (final CategoryModel c in categories) {
      final String? hex = c.colorHex?.trim();
      if (hex != null && hex.isNotEmpty) {
        categoryColors[c.id.trim().toLowerCase()] = hex;
        categoryColors[c.name.trim().toLowerCase()] = hex;
      }
    }

    final String? accountFilter = config.accountId;
    final String accountLabel = accountFilter == null
        ? 'All Accounts'
        : (accountNameById[accountFilter] ?? accountFilter);

    final List<IncomeEntry> rawWindowIncome = await repository.dataSource
        .getIncome(windowStartUtc, windowEndUtc);
    final List<ExpenseEntry> rawWindowExpenses = await repository.dataSource
        .getExpenses(windowStartUtc, windowEndUtc);

    final List<IncomeEntry> windowIncome = _filterIncomeByAccount(
      rawWindowIncome,
      accountFilter,
    );
    final List<ExpenseEntry> windowExpenses = _filterExpensesByAccount(
      rawWindowExpenses,
      accountFilter,
    );

    final List<PeriodGroupedSummary> periodSeries = repository
        .groupingCalculator
        .groupByPeriod(
          periodType: config.periodType,
          income: windowIncome,
          expenses: windowExpenses,
          categories: categories,
          expectedPeriods: ranges,
        );

    final PeriodSummary windowSummary = repository.summaryCalculator.calculate(
      income: windowIncome,
      expenses: windowExpenses,
      categories: categories,
    );

    final PeriodSummary activePeriodSummary = periodSeries.isEmpty
        ? PeriodSummary.empty
        : periodSeries.last.summary;

    final List<IncomeMethodTotal> incomeByMethod = repository.groupingCalculator
        .groupIncomeByMethod(income: windowIncome);

    final List<CategoryTotal> expensesByCategory = repository.groupingCalculator
        .groupExpensesByCategory(
          expenses: windowExpenses,
          categories: categories,
        );

    // Fetch full expense history once when needed for goals, prediction, or
    // rolling-window anomaly baselines.
    final bool needsFullHistory =
        config.sections.contains(ReportSection.goalSavings) ||
        config.sections.contains(ReportSection.expensePrediction) ||
        config.sections.contains(ReportSection.spendingAnomalies);

    final List<ExpenseEntry> allExpenses = needsFullHistory
        ? _filterExpensesByAccount(
            await repository.dataSource.getExpenses(
              DateTime.utc(2000, 1, 1),
              DateTime.utc(2100, 1, 1),
            ),
            accountFilter,
          )
        : const <ExpenseEntry>[];

    final List<GoalProgress> goalProgress =
        config.sections.contains(ReportSection.goalSavings)
        ? repository.goalSavingsCalculator.calculate(
            goals: goals,
            expenses: allExpenses,
            categories: categories,
          )
        : const <GoalProgress>[];

    PredictionReport? predictionReport;
    List<PeriodGroupedSummary> predictionPast5Months =
        const <PeriodGroupedSummary>[];
    if (config.sections.contains(ReportSection.expensePrediction)) {
      final PeriodRange targetMonthRange = PeriodHelper.rangeFor(
        PeriodType.month,
        anchorUtc,
      );
      final List<ExpenseEntry> priorExpenses = allExpenses
          .where(
            (ExpenseEntry e) => e.spentAt.isBefore(targetMonthRange.startUtc),
          )
          .toList(growable: false);

      final PredictionReport simReport = repository
          .simulationPredictionCalculator
          .predict(
            expenses: priorExpenses,
            categories: categories,
            referenceUtc: anchorUtc,
          );
      final PredictionReport regReport = repository.shrunkRegressionCalculator
          .predict(
            expenses: priorExpenses,
            categories: categories,
            referenceUtc: anchorUtc,
          );
      predictionReport =
          ShrunkLinearRegressionCalculator.combineWithSimulationRange(
            regressionReport: regReport,
            simulationReport: simReport,
          );

      final List<PeriodRange> past5Ranges = PeriodHelper.lastNMonths(
        anchorUtc,
        5,
        includeReferenceMonth: false,
      );
      final List<ExpenseEntry> past5Expenses = priorExpenses
          .where(
            (ExpenseEntry e) =>
                !e.spentAt.isBefore(past5Ranges.first.startUtc) &&
                e.spentAt.isBefore(past5Ranges.last.endUtcExclusive),
          )
          .toList(growable: false);
      predictionPast5Months = repository.groupingCalculator.groupByPeriod(
        periodType: PeriodType.month,
        income: const <IncomeEntry>[],
        expenses: past5Expenses,
        categories: categories,
        expectedPeriods: past5Ranges,
      );
    }

    List<SpendingAnomaly> anomalies = const <SpendingAnomaly>[];
    if (config.sections.contains(ReportSection.spendingAnomalies)) {
      final Set<String> windowKeys = ranges
          .map((PeriodRange r) => r.key)
          .toSet();
      final List<SpendingAnomaly> allDetected = repository.anomalyDetector
          .detect(
            expenses: allExpenses,
            categories: categories,
            periodType: config.periodType,
          );
      anomalies = allDetected
          .where((SpendingAnomaly a) => windowKeys.contains(a.periodKey))
          .toList(growable: false);
    }

    final List<ReportTransactionItem> transactions = _buildTransactionItems(
      income: windowIncome,
      expenses: windowExpenses,
      accountNameById: accountNameById,
      categoryNameById: categoryNameById,
    );

    return AnalyticsReportSnapshot(
      generatedAtUtc: generatedAtUtc,
      currencyCode: config.currencyCode.trim().toUpperCase(),
      periodType: config.periodType,
      periodLabel: formatActivePeriodLabel(config.periodType, activeRange),
      windowRangeLabel: formatWindowRangeLabel(config.periodType, ranges),
      activePeriodKey: activeRange.key,
      rangeStartUtc: windowStartUtc,
      rangeEndUtcExclusive: windowEndUtc,
      accountId: accountFilter,
      accountLabel: accountLabel,
      availableAccounts: List<AccountModel>.unmodifiable(accounts),
      includedSections: Set<ReportSection>.unmodifiable(config.sections),
      windowSummary: windowSummary,
      activePeriodSummary: activePeriodSummary,
      periodSeries: List<PeriodGroupedSummary>.unmodifiable(periodSeries),
      incomeByMethod: List<IncomeMethodTotal>.unmodifiable(incomeByMethod),
      expensesByCategory: List<CategoryTotal>.unmodifiable(expensesByCategory),
      goalProgress: List<GoalProgress>.unmodifiable(goalProgress),
      predictionReport: predictionReport,
      predictionPast5Months: List<PeriodGroupedSummary>.unmodifiable(
        predictionPast5Months,
      ),
      anomalies: List<SpendingAnomaly>.unmodifiable(anomalies),
      transactions: List<ReportTransactionItem>.unmodifiable(transactions),
      categoryColors: Map<String, String>.unmodifiable(categoryColors),
      chartPreference: config.chartPreference,
      subChartPreference: config.subChartPreference,
    );
  }

  /// Generates a clean filesystem-safe filename for a report.
  static String buildFileName(
    AnalyticsReportSnapshot snapshot,
    ReportExportFormat format,
  ) {
    final String granularity = switch (snapshot.periodType) {
      PeriodType.week => 'Weekly',
      PeriodType.month => 'Monthly',
      PeriodType.year => 'Yearly',
    };
    final String safePeriod = _sanitizeToken(snapshot.activePeriodKey);
    final String safeAccount = _sanitizeToken(snapshot.accountLabel);
    return 'FinPulse_${granularity}_${safePeriod}_$safeAccount.${format.extension}';
  }

  /// Formats an active period into a readable title (for example,
  /// `'December 2026'`, `'14 Dec – 20 Dec 2026'`, or `'2026'`).
  static String formatActivePeriodLabel(
    PeriodType periodType,
    PeriodRange range,
  ) {
    final DateTime start = range.startColombo;
    return switch (periodType) {
      PeriodType.month => '${_fullMonthNames[start.month - 1]} ${start.year}',
      PeriodType.year => '${start.year}',
      PeriodType.week => () {
        final DateTime end = start.add(const Duration(days: 6));
        final String sMonth = _shortMonthNames[start.month - 1];
        final String eMonth = _shortMonthNames[end.month - 1];
        if (start.month == end.month) {
          return '${start.day}–${end.day} $sMonth ${end.year}';
        }
        return '${start.day} $sMonth – ${end.day} $eMonth ${end.year}';
      }(),
    };
  }

  /// Formats a multi-period window into a compact span (for example,
  /// `'Jul 2026 – Dec 2026'`).
  static String formatWindowRangeLabel(
    PeriodType periodType,
    List<PeriodRange> ranges,
  ) {
    if (ranges.isEmpty) {
      return '';
    }
    if (ranges.length == 1) {
      return formatActivePeriodLabel(periodType, ranges.first);
    }
    final DateTime first = ranges.first.startColombo;
    final DateTime last = ranges.last.startColombo;
    return switch (periodType) {
      PeriodType.year => '${first.year} – ${last.year}',
      PeriodType.month =>
        first.year == last.year
            ? '${_shortMonthNames[first.month - 1]}–${_shortMonthNames[last.month - 1]} ${last.year}'
            : '${_shortMonthNames[first.month - 1]} ${first.year} – ${_shortMonthNames[last.month - 1]} ${last.year}',
      PeriodType.week => () {
        final DateTime lastEnd = last.add(const Duration(days: 6));
        return '${first.day} ${_shortMonthNames[first.month - 1]} – '
            '${lastEnd.day} ${_shortMonthNames[lastEnd.month - 1]} ${lastEnd.year}';
      }(),
    };
  }

  /// Formats a UTC timestamp in Asia/Colombo (`YYYY-MM-DD HH:mm`).
  static String formatColomboDateTime(DateTime utc) {
    final DateTime wall = PeriodHelper.toColomboWall(utc);
    final String y = wall.year.toString().padLeft(4, '0');
    final String m = wall.month.toString().padLeft(2, '0');
    final String d = wall.day.toString().padLeft(2, '0');
    final String hh = wall.hour.toString().padLeft(2, '0');
    final String mm = wall.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  /// Formats a UTC timestamp as a concise Colombo date (`DD MMM YYYY`).
  static String formatColomboDate(DateTime utc) {
    final DateTime wall = PeriodHelper.toColomboWall(utc);
    final String d = wall.day.toString().padLeft(2, '0');
    return '$d ${_shortMonthNames[wall.month - 1]} ${wall.year}';
  }

  /// Converts a snake_case or lowercase key into Title Case.
  static String formatDisplayLabel(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Other';
    }
    final String canonical = AnalyticsCategoryName.isGoalSavingsName(trimmed)
        ? 'Goal Savings'
        : trimmed;
    return canonical
        .split(RegExp(r'[\s_]+'))
        .where((String part) => part.isNotEmpty)
        .map(
          (String part) =>
              '${part[0].toUpperCase()}${part.length > 1 ? part.substring(1) : ''}',
        )
        .join(' ');
  }

  static List<IncomeEntry> _filterIncomeByAccount(
    List<IncomeEntry> entries,
    String? accountId,
  ) {
    if (accountId == null) {
      return entries;
    }
    return entries
        .where((IncomeEntry e) => e.accountId == accountId)
        .toList(growable: false);
  }

  static List<ExpenseEntry> _filterExpensesByAccount(
    List<ExpenseEntry> entries,
    String? accountId,
  ) {
    if (accountId == null) {
      return entries;
    }
    return entries
        .where((ExpenseEntry e) => e.accountId == accountId)
        .toList(growable: false);
  }

  static List<ReportTransactionItem> _buildTransactionItems({
    required List<IncomeEntry> income,
    required List<ExpenseEntry> expenses,
    required Map<String, String> accountNameById,
    required Map<String, String> categoryNameById,
  }) {
    final List<ReportTransactionItem> items = <ReportTransactionItem>[
      for (final IncomeEntry entry in income)
        ReportTransactionItem(
          id: entry.id,
          occurredAtUtc: entry.receivedAt,
          isCredit: true,
          description: (entry.note != null && entry.note!.trim().isNotEmpty)
              ? entry.note!.trim()
              : formatDisplayLabel(entry.method),
          categoryName: formatDisplayLabel(entry.method),
          accountId: entry.accountId,
          accountName: accountNameById[entry.accountId] ?? entry.accountId,
          amountMinor: entry.amount,
          note: entry.note,
        ),
      for (final ExpenseEntry entry in expenses)
        ReportTransactionItem(
          id: entry.id,
          occurredAtUtc: entry.spentAt,
          isCredit: false,
          description: entry.merchant.trim().isNotEmpty
              ? entry.merchant.trim()
              : formatDisplayLabel(
                  categoryNameById[entry.categoryId] ?? entry.categoryId,
                ),
          categoryName: formatDisplayLabel(
            categoryNameById[entry.categoryId] ?? entry.categoryId,
          ),
          accountId: entry.accountId,
          accountName: accountNameById[entry.accountId] ?? entry.accountId,
          amountMinor: entry.amount,
          note: entry.note,
        ),
    ];

    // Sort newest first to match the Transaction History screen.
    items.sort((ReportTransactionItem a, ReportTransactionItem b) {
      final int cmp = b.occurredAtUtc.compareTo(a.occurredAtUtc);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return items;
  }

  static String _sanitizeToken(String raw) {
    final String cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return cleaned.isEmpty ? 'Report' : cleaned;
  }
}
