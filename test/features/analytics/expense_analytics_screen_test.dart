import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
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
          repository: AnalyticsRepository(
            dataSource: const FakeAnalyticsDataSource(),
          ),
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Expense Analytics'), findsOneWidget);
    expect(find.text('Monthly : Oct 2026'), findsOneWidget);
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

  testWidgets('filters expense categories dynamically with chosen colors', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final FakeAnalyticsDataSource source = FakeAnalyticsDataSource(
      accounts: const <AccountModel>[
        AccountModel(
          id: 'a1',
          name: 'Primary',
          type: 'bank',
          currencyCode: 'LKR',
          isPrimary: true,
        ),
      ],
      categories: const <CategoryModel>[
        CategoryModel(id: 'food', name: 'food', colorHex: '#E11D48'),
        CategoryModel(id: 'transport', name: 'transport', colorHex: '#38BDF8'),
      ],
      expenses: <ExpenseEntry>[
        ExpenseEntry(
          id: 'e1',
          accountId: 'a1',
          categoryId: 'food',
          merchant: 'Market',
          amount: 6500000,
          spentAt: DateTime.utc(2026, 9, 12, 12),
        ),
        ExpenseEntry(
          id: 'e2',
          accountId: 'a1',
          categoryId: 'transport',
          merchant: 'Transit',
          amount: 1500000,
          spentAt: DateTime.utc(2026, 10, 2, 12),
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapApp(
        ExpenseAnalyticsScreen(
          repository: AnalyticsRepository(dataSource: source),
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('LKR 80,000'), findsOneWidget);
    expect(find.text('All (2)'), findsOneWidget);

    await tester.tap(find.text('Transport').first);
    await tester.pumpAndSettle();

    expect(find.text('Transport - Monthly Spend'), findsOneWidget);
    expect(find.text('LKR 15,000'), findsNWidgets(2));
  });
}
