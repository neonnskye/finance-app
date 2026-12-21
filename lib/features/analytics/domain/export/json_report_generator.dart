import 'dart:convert';
import 'dart:typed_data';

import '../../ui/formatters/analytics_money_formatter.dart';
import '../anomaly_detector.dart';
import '../goal_savings_calculator.dart';
import '../grouping_calculator.dart';
import '../prediction_calculator.dart';
import 'analytics_report_builder.dart';
import 'report_export_models.dart';

/// Pure-Dart generator that serializes an [AnalyticsReportSnapshot] into a
/// clean, indented, versioned UTF-8 JSON document.
///
/// Preserves exact integer minor units (`*_minor`) alongside human-readable
/// formatted currency strings (`*_formatted`) for every monetary figure.
class JsonReportGenerator {
  /// Creates a [JsonReportGenerator].
  const JsonReportGenerator();

  static const JsonEncoder _encoder = JsonEncoder.withIndent('  ');

  /// Encodes [snapshot] into UTF-8 JSON bytes.
  Uint8List generate(AnalyticsReportSnapshot snapshot) {
    final String currency = snapshot.currencyCode;
    final Map<String, Object?> sections = <String, Object?>{};

    if (snapshot.includes(ReportSection.overview)) {
      sections[ReportSection.overview.id] = _buildOverviewSection(
        snapshot,
        currency,
      );
    }
    if (snapshot.includes(ReportSection.transactions)) {
      sections[ReportSection.transactions.id] = _buildTransactionsSection(
        snapshot,
        currency,
      );
    }
    if (snapshot.includes(ReportSection.income)) {
      sections[ReportSection.income.id] = _buildIncomeSection(
        snapshot,
        currency,
      );
    }
    if (snapshot.includes(ReportSection.expenses)) {
      sections[ReportSection.expenses.id] = _buildExpensesSection(
        snapshot,
        currency,
      );
    }
    if (snapshot.includes(ReportSection.goalSavings)) {
      sections[ReportSection.goalSavings.id] = _buildGoalsSection(
        snapshot,
        currency,
      );
    }
    if (snapshot.includes(ReportSection.expensePrediction)) {
      sections[ReportSection.expensePrediction.id] = _buildPredictionSection(
        snapshot,
        currency,
      );
    }
    if (snapshot.includes(ReportSection.spendingAnomalies)) {
      sections[ReportSection.spendingAnomalies.id] = _buildAnomaliesSection(
        snapshot,
        currency,
      );
    }

    final Map<String, Object?> payload = <String, Object?>{
      'schemaVersion': '1.0',
      'metadata': <String, Object?>{
        'app': 'FinPulse',
        'module': 'Financial Analytics',
        'generatedAtUtc': snapshot.generatedAtUtc.toUtc().toIso8601String(),
        'generatedAtColombo': AnalyticsReportBuilder.formatColomboDateTime(
          snapshot.generatedAtUtc,
        ),
        'timezone': 'Asia/Colombo (+05:30)',
        'currency': currency,
        'periodType': snapshot.periodType.name,
        'periodLabel': snapshot.periodLabel,
        'windowRangeLabel': snapshot.windowRangeLabel,
        'rangeStartUtc': snapshot.rangeStartUtc.toUtc().toIso8601String(),
        'rangeEndUtcExclusive': snapshot.rangeEndUtcExclusive
            .toUtc()
            .toIso8601String(),
        'accountScope': snapshot.accountLabel,
        'accountId': snapshot.accountId,
        'includedSections': snapshot.includedSections
            .map((ReportSection s) => s.id)
            .toList(growable: false),
      },
      'sections': sections,
    };

    return Uint8List.fromList(utf8.encode('${_encoder.convert(payload)}\n'));
  }

  Map<String, Object?> _buildOverviewSection(
    AnalyticsReportSnapshot snapshot,
    String currency,
  ) {
    final int income = snapshot.windowSummary.totalIncome;
    final int expenses = snapshot.windowSummary.totalExpenses;
    final int goals = snapshot.windowSummary.totalGoalSavings;
    final int net = snapshot.windowSummary.netSavings;

    return <String, Object?>{
      'windowTotals': <String, Object?>{
        'incomeMinor': income,
        'incomeFormatted': AnalyticsMoneyFormatter.formatWithCode(
          income,
          currency,
        ),
        'expensesMinor': expenses,
        'expensesFormatted': AnalyticsMoneyFormatter.formatWithCode(
          expenses,
          currency,
        ),
        'goalSavingsMinor': goals,
        'goalSavingsFormatted': AnalyticsMoneyFormatter.formatWithCode(
          goals,
          currency,
        ),
        'netSavingsMinor': net,
        'netSavingsFormatted': AnalyticsMoneyFormatter.formatWithCode(
          net,
          currency,
        ),
      },
      'periodSeries': <Map<String, Object?>>[
        for (final PeriodGroupedSummary p in snapshot.periodSeries)
          <String, Object?>{
            'periodKey': p.periodKey,
            'label': p.label,
            'incomeMinor': p.summary.totalIncome,
            'incomeFormatted': AnalyticsMoneyFormatter.formatWithCode(
              p.summary.totalIncome,
              currency,
            ),
            'expensesMinor': p.summary.totalExpenses,
            'expensesFormatted': AnalyticsMoneyFormatter.formatWithCode(
              p.summary.totalExpenses,
              currency,
            ),
            'goalSavingsMinor': p.summary.totalGoalSavings,
            'netSavingsMinor': p.summary.netSavings,
          },
      ],
    };
  }

  Map<String, Object?> _buildTransactionsSection(
    AnalyticsReportSnapshot snapshot,
    String currency,
  ) {
    final int totalCredits = snapshot.transactionsCreditTotalMinor;
    final int totalDebits = snapshot.transactionsDebitTotalMinor;
    return <String, Object?>{
      'count': snapshot.transactions.length,
      'totalCreditsMinor': totalCredits,
      'totalCreditsFormatted': AnalyticsMoneyFormatter.formatWithCode(
        totalCredits,
        currency,
      ),
      'totalDebitsMinor': totalDebits,
      'totalDebitsFormatted': AnalyticsMoneyFormatter.formatWithCode(
        totalDebits,
        currency,
      ),
      'items': <Map<String, Object?>>[
        for (final ReportTransactionItem tx in snapshot.transactions)
          <String, Object?>{
            'id': tx.id,
            'occurredAtUtc': tx.occurredAtUtc.toUtc().toIso8601String(),
            'occurredAtColombo': AnalyticsReportBuilder.formatColomboDateTime(
              tx.occurredAtUtc,
            ),
            'type': tx.isCredit ? 'credit' : 'debit',
            'typeLabel': tx.typeLabel,
            'description': tx.description,
            'category': tx.categoryName,
            'accountId': tx.accountId,
            'accountName': tx.accountName,
            'amountMinor': tx.amountMinor,
            'signedAmountMinor': tx.signedAmountMinor,
            'amountFormatted': AnalyticsMoneyFormatter.formatWithCode(
              tx.amountMinor,
              currency,
            ),
            if (tx.note != null && tx.note!.trim().isNotEmpty) 'note': tx.note,
          },
      ],
    };
  }

  Map<String, Object?> _buildIncomeSection(
    AnalyticsReportSnapshot snapshot,
    String currency,
  ) {
    final int total = snapshot.windowSummary.totalIncome;
    return <String, Object?>{
      'totalIncomeMinor': total,
      'totalIncomeFormatted': AnalyticsMoneyFormatter.formatWithCode(
        total,
        currency,
      ),
      'periodTrend': <Map<String, Object?>>[
        for (final PeriodGroupedSummary p in snapshot.periodSeries)
          <String, Object?>{
            'periodKey': p.periodKey,
            'label': p.label,
            'amountMinor': p.summary.totalIncome,
            'amountFormatted': AnalyticsMoneyFormatter.formatWithCode(
              p.summary.totalIncome,
              currency,
            ),
          },
      ],
      'streams': <Map<String, Object?>>[
        for (final IncomeMethodTotal m in snapshot.incomeByMethod)
          <String, Object?>{
            'method': AnalyticsReportBuilder.formatDisplayLabel(m.method),
            'amountMinor': m.totalAmount,
            'amountFormatted': AnalyticsMoneyFormatter.formatWithCode(
              m.totalAmount,
              currency,
            ),
            'sharePercent': total > 0
                ? double.parse(
                    ((m.totalAmount / total) * 100.0).toStringAsFixed(1),
                  )
                : 0.0,
          },
      ],
    };
  }

  Map<String, Object?> _buildExpensesSection(
    AnalyticsReportSnapshot snapshot,
    String currency,
  ) {
    final int total = snapshot.windowSummary.totalExpenses;
    return <String, Object?>{
      'totalExpensesMinor': total,
      'totalExpensesFormatted': AnalyticsMoneyFormatter.formatWithCode(
        total,
        currency,
      ),
      'periodTrend': <Map<String, Object?>>[
        for (final PeriodGroupedSummary p in snapshot.periodSeries)
          <String, Object?>{
            'periodKey': p.periodKey,
            'label': p.label,
            'amountMinor': p.summary.totalExpenses,
            'amountFormatted': AnalyticsMoneyFormatter.formatWithCode(
              p.summary.totalExpenses,
              currency,
            ),
          },
      ],
      'categories': <Map<String, Object?>>[
        for (final CategoryTotal c in snapshot.expensesByCategory)
          <String, Object?>{
            'categoryId': c.categoryId,
            'categoryName': AnalyticsReportBuilder.formatDisplayLabel(
              c.categoryName,
            ),
            'amountMinor': c.totalAmount,
            'amountFormatted': AnalyticsMoneyFormatter.formatWithCode(
              c.totalAmount,
              currency,
            ),
            'sharePercent': total > 0
                ? double.parse(
                    ((c.totalAmount / total) * 100.0).toStringAsFixed(1),
                  )
                : 0.0,
          },
      ],
    };
  }

  Map<String, Object?> _buildGoalsSection(
    AnalyticsReportSnapshot snapshot,
    String currency,
  ) {
    final int totalContributed = snapshot.goalProgress.fold<int>(
      0,
      (int sum, GoalProgress g) => sum + g.totalContributed,
    );
    final int totalTarget = snapshot.goalProgress.fold<int>(
      0,
      (int sum, GoalProgress g) => sum + g.goal.targetAmount,
    );
    return <String, Object?>{
      'totalContributedMinor': totalContributed,
      'totalContributedFormatted': AnalyticsMoneyFormatter.formatWithCode(
        totalContributed,
        currency,
      ),
      'totalTargetMinor': totalTarget,
      'totalTargetFormatted': AnalyticsMoneyFormatter.formatWithCode(
        totalTarget,
        currency,
      ),
      'goals': <Map<String, Object?>>[
        for (final GoalProgress g in snapshot.goalProgress)
          <String, Object?>{
            'id': g.goal.id,
            'name': g.goal.name,
            'savedMinor': g.totalContributed,
            'savedFormatted': AnalyticsMoneyFormatter.formatWithCode(
              g.totalContributed,
              currency,
            ),
            'targetMinor': g.goal.targetAmount,
            'targetFormatted': AnalyticsMoneyFormatter.formatWithCode(
              g.goal.targetAmount,
              currency,
            ),
            'remainingMinor': g.remainingAmount,
            'progressPercent': double.parse(
              (g.progressRatio * 100.0).toStringAsFixed(1),
            ),
          },
      ],
    };
  }

  Map<String, Object?> _buildPredictionSection(
    AnalyticsReportSnapshot snapshot,
    String currency,
  ) {
    final PredictionReport? report = snapshot.predictionReport;
    if (report == null) {
      return <String, Object?>{'available': false};
    }

    final ExpensePrediction overall = report.overall;
    final List<MapEntry<String, ExpensePrediction>> sortedCategories =
        report.byCategory.entries.toList()..sort(
          (a, b) => b.value.predictedAmount.compareTo(a.value.predictedAmount),
        );

    return <String, Object?>{
      'available': overall.method != PredictionMethod.insufficientData,
      'targetMonthKey': report.targetMonthKey,
      'overall': _predictionToJson(overall, currency),
      'past5Months': <Map<String, Object?>>[
        for (final PeriodGroupedSummary p in snapshot.predictionPast5Months)
          <String, Object?>{
            'periodKey': p.periodKey,
            'label': p.label,
            'expensesMinor': p.summary.totalExpenses,
            'expensesFormatted': AnalyticsMoneyFormatter.formatWithCode(
              p.summary.totalExpenses,
              currency,
            ),
          },
      ],
      'byCategory': <Map<String, Object?>>[
        for (final MapEntry<String, ExpensePrediction> entry
            in sortedCategories)
          <String, Object?>{
            'category': AnalyticsReportBuilder.formatDisplayLabel(entry.key),
            ..._predictionToJson(entry.value, currency),
          },
      ],
    };
  }

  Map<String, Object?> _predictionToJson(
    ExpensePrediction prediction,
    String currency,
  ) {
    return <String, Object?>{
      'predictedAmountMinor': prediction.predictedAmount,
      'predictedAmountFormatted': AnalyticsMoneyFormatter.formatWithCode(
        prediction.predictedAmount,
        currency,
      ),
      'method': prediction.method.name,
      'monthsUsed': prediction.monthsUsed,
      if (prediction.rangeMin != null) 'rangeMinMinor': prediction.rangeMin,
      if (prediction.rangeMax != null) 'rangeMaxMinor': prediction.rangeMax,
      if (prediction.hasRange)
        'range90Formatted':
            '${AnalyticsMoneyFormatter.formatWithCode(prediction.rangeMin!, currency)} – '
            '${AnalyticsMoneyFormatter.formatAmount(prediction.rangeMax!)}',
      if (prediction.rSquared != null)
        'rSquared': double.parse(prediction.rSquared!.toStringAsFixed(4)),
    };
  }

  Map<String, Object?> _buildAnomaliesSection(
    AnalyticsReportSnapshot snapshot,
    String currency,
  ) {
    final int totalAnomaly = snapshot.totalAnomalyAmountMinor;
    return <String, Object?>{
      'periodType': snapshot.periodType.name,
      'count': snapshot.anomalies.length,
      'totalAnomalousAmountMinor': totalAnomaly,
      'totalAnomalousAmountFormatted': AnalyticsMoneyFormatter.formatWithCode(
        totalAnomaly,
        currency,
      ),
      'items': <Map<String, Object?>>[
        for (final SpendingAnomaly a in snapshot.anomalies)
          <String, Object?>{
            'id': a.id,
            'periodKey': a.periodKey,
            'category': AnalyticsReportBuilder.formatDisplayLabel(
              a.categoryName,
            ),
            'actualMinor': a.actual,
            'actualFormatted': AnalyticsMoneyFormatter.formatWithCode(
              a.actual,
              currency,
            ),
            'baselineMedianMinor': a.expected,
            'baselineMedianFormatted': AnalyticsMoneyFormatter.formatWithCode(
              a.expected,
              currency,
            ),
            'excessMinor': a.difference,
            'displayAmountMinor': a.displayAmount,
            'displayAmountFormatted': AnalyticsMoneyFormatter.formatWithCode(
              a.displayAmount,
              currency,
            ),
            'isCategoryTotalAnomalous': a.isCategoryTotalAnomalous,
            if (a.modifiedZScore != null)
              'modifiedZScore': double.parse(
                a.modifiedZScore!.toStringAsFixed(2),
              ),
            'flaggedTransactions': <Map<String, Object?>>[
              for (final tx in a.displayTransactions)
                <String, Object?>{
                  'id': tx.id,
                  'merchant': tx.merchant,
                  'spentAtColombo': AnalyticsReportBuilder.formatColomboDate(
                    tx.spentAt,
                  ),
                  'amountMinor': tx.amount,
                  'amountFormatted': AnalyticsMoneyFormatter.formatWithCode(
                    tx.amount,
                    currency,
                  ),
                  'isSingleTransactionOutlier': a.singleTransactionOutlierIds
                      .contains(tx.id),
                },
            ],
          },
      ],
    };
  }
}
