import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/domain/models/analytics_transaction.dart';
import 'package:finance_app/features/analytics/ui/views/expense_analytics_screen.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';

import 'analytics_test_fakes.dart';

Widget _wrapApp(Widget home) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: home,
  );
}

void main() {
  testWidgets('renders empty Expense Analytics state without dummy data', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapApp(
        ExpenseAnalyticsScreen(
          dataSource: const FakeAnalyticsDataSource(),
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Expense Analytics'), findsOneWidget);
    expect(find.text('Monthly : 2026'), findsOneWidget);
    expect(find.text('LKR 0'), findsNWidgets(2));
    expect(find.text('All (0)'), findsOneWidget);
    expect(
      find.text('No expenses recorded for this period yet.'),
      findsOneWidget,
    );
    expect(
      find.text('No expense categories found in this period.'),
      findsOneWidget,
    );
  });

  testWidgets('filters expense categories and shows injected budget label', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final FakeAnalyticsDataSource source = FakeAnalyticsDataSource(
      categories: const [
        AnalyticsCategory(
          id: 'cat-food',
          name: 'Food',
          type: AnalyticsTransactionType.expense,
          colorValue: 0xFFFF5C6C,
        ),
        AnalyticsCategory(
          id: 'cat-transport',
          name: 'Transport',
          type: AnalyticsTransactionType.expense,
          colorValue: 0xFF38BDF8,
        ),
      ],
      categoryBudgetsMinor: const {'cat-food': 7000000},
      transactions: [
        AnalyticsTransaction(
          id: 'e1',
          accountId: 'a1',
          categoryId: 'cat-food',
          type: AnalyticsTransactionType.expense,
          amountMinor: 6500000,
          currencyCode: 'LKR',
          merchant: 'Market',
          occurredAtUtcMs: utcMsForLocalDate(2026, 9, 12),
        ),
        AnalyticsTransaction(
          id: 'e2',
          accountId: 'a1',
          categoryId: 'cat-transport',
          type: AnalyticsTransactionType.expense,
          amountMinor: 1500000,
          currencyCode: 'LKR',
          merchant: 'Transit',
          occurredAtUtcMs: utcMsForLocalDate(2026, 10, 2),
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapApp(
        ExpenseAnalyticsScreen(dataSource: source, clock: fixedAnalyticsClock),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('LKR 80,000'), findsNWidgets(2));
    expect(find.text('All (2)'), findsOneWidget);

    await tester.tap(find.text('Food').first);
    await tester.pumpAndSettle();

    expect(find.text('Food - Monthly Spend'), findsOneWidget);
    expect(find.text('Budget: LKR 70K'), findsOneWidget);
  });
}
