import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/goal_model.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/ui/views/goal_savings_analytics_screen.dart';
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
  testWidgets('renders empty Goal Savings Analytics state without dummy data', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapApp(
        GoalSavingsAnalyticsScreen(
          repository: AnalyticsRepository(
            dataSource: const FakeAnalyticsDataSource(),
          ),
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Goal Savings Analytics'), findsOneWidget);
    expect(find.text('Monthly : Oct 2026'), findsOneWidget);
    expect(find.text('LKR 0'), findsNWidgets(2));
    expect(find.text('All (0)'), findsOneWidget);
    expect(
      find.text('No goal savings contributions recorded yet.'),
      findsOneWidget,
    );
    expect(find.text('No active savings targets yet.'), findsOneWidget);
  });

  testWidgets('filters goals dynamically and updates target progress card', (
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
        CategoryModel(
          id: 'goal_savings',
          name: 'goal_savings',
          colorHex: '#32C5FF',
        ),
      ],
      goals: <GoalModel>[
        GoalModel(
          id: 'goal-emergency',
          name: 'Emergency Fund',
          targetAmount: 150000000,
          deadline: DateTime.utc(2027, 12, 31),
          createdAt: DateTime.utc(2026, 1, 1),
        ),
        GoalModel(
          id: 'goal-trip',
          name: 'Vacation',
          targetAmount: 25000000,
          deadline: DateTime.utc(2027, 6, 30),
          createdAt: DateTime.utc(2026, 1, 2),
        ),
      ],
      expenses: <ExpenseEntry>[
        ExpenseEntry(
          id: 'c1',
          accountId: 'a1',
          categoryId: 'goal_savings',
          merchant: 'Emergency Fund',
          amount: 100000000,
          spentAt: DateTime.utc(2026, 9, 10, 12),
          goalId: 'goal-emergency',
        ),
        ExpenseEntry(
          id: 'c2',
          accountId: 'a1',
          categoryId: 'goal_savings',
          merchant: 'Vacation',
          amount: 20000000,
          spentAt: DateTime.utc(2026, 10, 10, 12),
          goalId: 'goal-trip',
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapApp(
        GoalSavingsAnalyticsScreen(
          repository: AnalyticsRepository(dataSource: source),
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('LKR 1,200,000'), findsOneWidget);
    expect(find.text('All (2)'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await tester.tap(find.text('Emergency Fund').first);
    await tester.pumpAndSettle();

    expect(find.text('LKR 1,000,000'), findsOneWidget);
    expect(find.text('/ 1,500,000'), findsOneWidget);
    expect(find.text('Other Active Savings Targets'), findsOneWidget);
    expect(find.text('LKR 200K / 250K'), findsOneWidget);
  });
}
