import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/drift_analytics_data_source.dart';
import 'package:finance_app/features/analytics/data/sources/mock_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/anomaly_detector.dart';
import 'package:finance_app/features/analytics/domain/goal_savings_calculator.dart';
import 'package:finance_app/features/analytics/domain/grouping_calculator.dart';
import 'package:finance_app/features/analytics/domain/period.dart';
import 'package:finance_app/features/analytics/domain/prediction_calculator.dart';
import 'package:finance_app/features/analytics/domain/summary_calculator.dart';

import 'helpers/mock_disk_loader.dart';

void main() {
  group('DriftAnalyticsDataSource with AppDatabase', () {
    late AppDatabase database;
    late DriftTransactionRepository txRepo;
    late DriftAnalyticsDataSource driftSource;
    late AnalyticsRepository driftAnalyticsRepo;

    setUp(() {
      database = AppDatabase(NativeDatabase.memory());
      txRepo = DriftTransactionRepository(database: database);
      driftSource = DriftAnalyticsDataSource(database: database);
      driftAnalyticsRepo = AnalyticsRepository(dataSource: driftSource);
    });

    tearDown(() async {
      await database.close();
    });

    test('reads seeded accounts & categories, maps credit/debit transactions, excludes transfers, and computes summaries & anomalies', () async {
      expect(await driftSource.getLatestTransactionDateUtc(), isNull);
      expect(await driftSource.getGoals(), isEmpty);

      final List<AccountModel> accounts = await driftSource.getAccounts();
      final List<CategoryModel> categories = await driftSource.getCategories();
      expect(accounts, isNotEmpty);
      expect(
        categories.map((CategoryModel c) => c.id),
        containsAll(<String>['groceries', 'shopping', 'bills', 'salary']),
      );

      final String accountId = accounts.first.id;
      final DateTime created = DateTime.utc(2026, 6, 1, 6, 0);

      // Seed 4 normal prior months (Feb-May) of Shopping (~4,000-4,600 LKR)
      // + 1 salary credit + 1 internal transfer (excluded) + 1 June Shopping spike (10,000 LKR).
      final List<TransactionRecord> records = <TransactionRecord>[
        for (final (int month, int amount) in <(int, int)>[
          (2, 400000),
          (3, 420000),
          (4, 440000),
          (5, 460000),
          (6, 1000000),
        ])
          TransactionRecord(
            id: 'shop_$month',
            accountId: accountId,
            transactionType: TransactionDirection.debit,
            amountMinor: amount,
            currency: 'LKR',
            bankName: 'Commercial Bank',
            description: month == 6 ? 'Apple Store' : 'Odel',
            category: TransactionCategory.shopping,
            categoryId: 'shopping',
            occurredAt: DateTime.utc(2026, month, 10, 6, 30),
            source: TransactionSource.manual,
            createdAt: created,
            updatedAt: created,
          ),
        TransactionRecord(
          id: 'sal_6',
          accountId: accountId,
          transactionType: TransactionDirection.credit,
          amountMinor: 25000000,
          currency: 'LKR',
          bankName: 'Commercial Bank',
          description: 'Monthly Salary',
          category: TransactionCategory.bills,
          categoryId: 'salary',
          occurredAt: DateTime.utc(2026, 6, 1, 6, 30),
          source: TransactionSource.manual,
          createdAt: created,
          updatedAt: created,
        ),
        TransactionRecord(
          id: 'xfer_6',
          accountId: accountId,
          transactionType: TransactionDirection.debit,
          amountMinor: 500000,
          currency: 'LKR',
          bankName: 'Commercial Bank',
          description: 'Internal Transfer',
          category: TransactionCategory.bills,
          categoryId: 'transfers',
          occurredAt: DateTime.utc(2026, 6, 12, 6, 30),
          source: TransactionSource.manual,
          createdAt: created,
          updatedAt: created,
        ),
      ];

      for (final TransactionRecord record in records) {
        await txRepo.recordTransaction(record);
      }

      final DateTime juneRef = DateTime.utc(2026, 6, 15, 6, 30);
      final PeriodRange juneRange = PeriodHelper.rangeFor(
        PeriodType.month,
        juneRef,
      );

      final List<IncomeEntry> juneIncome = await driftSource.getIncome(
        juneRange.startUtc,
        juneRange.endUtcExclusive,
      );
      expect(juneIncome.length, 1);
      expect(juneIncome.single.method, 'salary');
      expect(juneIncome.single.amount, 25000000);

      final List<ExpenseEntry> juneExpenses = await driftSource.getExpenses(
        juneRange.startUtc,
        juneRange.endUtcExclusive,
      );
      expect(juneExpenses.length, 1);
      expect(juneExpenses.single.categoryId, 'shopping');
      expect(juneExpenses.single.merchant, 'Apple Store');
      expect(juneExpenses.single.amount, 1000000);

      // Transfer on June 12 is ignored, so latest non-transfer date is June 10.
      expect(
        await driftSource.getLatestTransactionDateUtc(),
        DateTime.utc(2026, 6, 10, 6, 30),
      );

      final PeriodSummary summary = await driftAnalyticsRepo.getSummary(
        PeriodType.month,
        juneRef,
      );
      expect(summary.totalIncome, 25000000);
      expect(summary.totalExpenses, 1000000);
      expect(summary.netSavings, 24000000);

      final List<SpendingAnomaly> juneAnomalies = await driftAnalyticsRepo
          .getAnomalies(targetPeriodKey: '2026-06');
      expect(juneAnomalies.length, 1);
      expect(juneAnomalies.single.categoryName, 'shopping');
      expect(juneAnomalies.single.actual, 1000000);
      expect(juneAnomalies.single.modifiedZScore, greaterThan(3.5));

      final PredictionReport juneForecast = await driftAnalyticsRepo
          .getFinalizedPrediction(juneRef);
      expect(juneForecast.targetMonthKey, '2026-06');
      expect(
        juneForecast.overall.method,
        PredictionMethod.shrunkLinearRegression,
      );
      expect(juneForecast.overall.monthsUsed, 4);
      expect(juneForecast.overall.hasRange, isTrue);
      expect(
        juneForecast.overall.predictedAmount,
        inInclusiveRange(
          juneForecast.overall.rangeMin!,
          juneForecast.overall.rangeMax!,
        ),
      );
      expect(juneForecast.byCategory.keys, contains('shopping'));
    });
  });

  group('AnalyticsRepository with MockAnalyticsDataSource', () {
    late AnalyticsRepository repository;
    late Map<String, Object?> expected;

    setUp(() async {
      final MockAnalyticsDataSource source = createDiskMockDataSource();
      repository = AnalyticsRepository(dataSource: source);
      expected = await loadExpectedResults();
    });

    test('getSummary, getCategoryBreakdown, and getIncomeByMethod match answer key', () async {
      final Map<String, Object?> monthly =
          expected['monthly']! as Map<String, Object?>;
      final Map<String, Object?> novExpected =
          monthly['2025-11']! as Map<String, Object?>;
      final DateTime nov2025 = DateTime.utc(2025, 11, 15, 6, 30);

      final PeriodSummary summary = await repository.getSummary(
        PeriodType.month,
        nov2025,
      );
      expect(summary.totalIncome, novExpected['income']);
      expect(summary.totalExpenses, novExpected['expenses']);
      expect(summary.totalGoalSavings, novExpected['goal_savings']);
      expect(summary.netSavings, novExpected['savings']);

      final List<CategoryTotal> breakdown = await repository
          .getCategoryBreakdown(PeriodType.month, nov2025);
      final Map<String, int> breakdownMap = {
        for (final CategoryTotal item in breakdown)
          item.categoryName: item.totalAmount,
      };
      expect(breakdownMap, novExpected['by_category']);

      final List<IncomeMethodTotal> methods = await repository
          .getIncomeByMethod(PeriodType.month, nov2025);
      expect({
        for (final IncomeMethodTotal m in methods) m.method: m.totalAmount,
      }, novExpected['income_by_method']);
    });

    test('getMonthlySeries, getGoalProgress, getPrediction, and getAnomalies return expected data', () async {
      final DateTime dec2025 = DateTime.utc(2025, 12, 28, 6, 30);

      final List<PeriodGroupedSummary> series = await repository
          .getMonthlySeries(6, referenceDate: dec2025);
      expect(series.length, 6);
      expect(series.first.periodKey, '2025-07');
      expect(series.last.periodKey, '2025-12');

      final List<GoalProgress> goals = await repository.getGoalProgress();
      expect(goals.length, 1);
      expect(goals.single.goal.name, 'Savings Goal');

      final PredictionReport prediction = await repository.getPrediction(
        dec2025,
      );
      expect(prediction.targetMonthKey, '2025-12');
      expect(prediction.overall.method, PredictionMethod.linearRegression);

      final PredictionReport finalized = await repository
          .getFinalizedPrediction(dec2025);
      expect(finalized.targetMonthKey, '2025-12');
      expect(finalized.overall.method, PredictionMethod.shrunkLinearRegression);
      expect(finalized.overall.monthsUsed, 11);
      expect(finalized.overall.hasRange, isTrue);
      expect(
        finalized.overall.predictedAmount,
        inInclusiveRange(
          finalized.overall.rangeMin!,
          finalized.overall.rangeMax!,
        ),
      );

      final List<SpendingAnomaly> octAnomalies = await repository.getAnomalies(
        targetMonthKey: '2025-10',
      );
      expect(
        octAnomalies.map((SpendingAnomaly a) => a.categoryName),
        contains('transportation'),
      );
      expect(octAnomalies.first.modifiedZScore, greaterThan(3.5));
    });
  });
}
