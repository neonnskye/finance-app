import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/goal_model.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/period.dart';
import 'package:finance_app/features/analytics/domain/prediction_calculator.dart';
import 'package:finance_app/features/analytics/ui/formatters/analytics_money_formatter.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_provider.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_reference_date_provider.dart';
import 'package:finance_app/features/analytics/ui/views/analytics_dashboard_screen.dart';
import 'package:finance_app/features/analytics/ui/views/expense_prediction_screen.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';

import 'helpers/mock_disk_loader.dart';

class _EmptyDataSource implements AnalyticsDataSource {
  const _EmptyDataSource();

  @override
  Future<List<AccountModel>> getAccounts() async => const <AccountModel>[];

  @override
  Future<List<CategoryModel>> getCategories() async => const <CategoryModel>[];

  @override
  Future<List<ExpenseEntry>> getExpenses(
    DateTime fromUtc,
    DateTime toUtc,
  ) async => const <ExpenseEntry>[];

  @override
  Future<List<GoalModel>> getGoals() async => const <GoalModel>[];

  @override
  Future<List<IncomeEntry>> getIncome(DateTime fromUtc, DateTime toUtc) async =>
      const <IncomeEntry>[];

  @override
  Future<DateTime?> getLatestTransactionDateUtc() async => null;
}

Widget _wrapApp(Widget home) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: home,
  );
}

void main() {
  testWidgets(
    'renders clean empty Expenses Prediction Analysis screen without dummy data',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsProvider provider = AnalyticsProvider(
        repository: const AnalyticsRepository(dataSource: _EmptyDataSource()),
        initialReferenceUtc: DateTime.utc(2025, 12, 28, 6, 30),
      );
      addTearDown(provider.dispose);
      await provider.load();

      await tester.pumpWidget(
        _wrapApp(ExpensePredictionScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Expenses Prediction Analysis'), findsOneWidget);
      expect(find.text('All Outflows'), findsOneWidget);
      expect(find.text('Expected Next Month Expense'), findsOneWidget);
      expect(
        find.text(
          'Not enough completed monthly history to forecast next month yet.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('No historical monthly expenses available to chart yet.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'opens from Dashboard, displays finalized forecast amount, compares Past 5 Months vs Dec Forecast, and switches categories',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final AnalyticsReferenceDateProvider refProvider =
          AnalyticsReferenceDateProvider();
      addTearDown(refProvider.dispose);

      final AnalyticsProvider provider = AnalyticsProvider(
        repository: repository,
        referenceDateProvider: refProvider,
        initialPeriod: PeriodType.month,
      );
      addTearDown(provider.dispose);
      await provider.load();

      // Open from Dashboard Expenses prediction banner
      await tester.pumpWidget(
        _wrapApp(AnalyticsDashboardScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Expenses prediction'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Expenses prediction'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Expenses Prediction Analysis'), findsOneWidget);
      expect(find.text('All Outflows'), findsOneWidget);
      expect(find.text('Expected Next Month Expense'), findsOneWidget);
      expect(find.text('Past 5 Months vs. Dec Forecast'), findsOneWidget);
      expect(find.text('Actual'), findsOneWidget);
      expect(find.text('Est.'), findsOneWidget);
      expect(find.text('Dec*'), findsOneWidget);

      // Verify All Outflows displays Phase 2 finalized amount cleanly without
      // the 90% range subtitle text on the hero card
      final ExpensePrediction overall = provider.activeSimulationPrediction!;
      expect(overall.method, PredictionMethod.shrunkLinearRegression);
      expect(overall.hasRange, isTrue);
      final String overallFinalizedText =
          AnalyticsMoneyFormatter.formatWithCode(
            overall.predictedAmount,
            'LKR',
          );
      expect(find.text(overallFinalizedText), findsOneWidget);
      expect(find.textContaining('90% Range:'), findsNothing);

      // Tap a category pill (e.g. Shopping) -> updates headline to Shopping
      await tester.tap(find.text('Shopping'));
      await tester.pumpAndSettle();
      expect(provider.selectedPredictionCategory, 'shopping');
      final ExpensePrediction shoppingPred =
          provider.activeSimulationPrediction!;
      final String shoppingFinalizedText =
          AnalyticsMoneyFormatter.formatWithCode(
            shoppingPred.predictedAmount,
            'LKR',
          );
      expect(find.text(shoppingFinalizedText), findsOneWidget);
      expect(find.textContaining('90% Range:'), findsNothing);
      expect(find.text(overallFinalizedText), findsNothing);

      // Tap All Outflows -> switches back to overall finalized prediction
      await tester.tap(find.text('All Outflows'));
      await tester.pumpAndSettle();
      expect(provider.selectedPredictionCategory, isNull);
      expect(find.text(overallFinalizedText), findsOneWidget);
    },
  );
}
