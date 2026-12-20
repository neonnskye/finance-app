import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/domain/models/analytics_goal.dart';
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
          dataSource: const FakeAnalyticsDataSource(),
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Goal Savings Analytics'), findsOneWidget);
    expect(find.text('Monthly : 2026'), findsOneWidget);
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
      goals: const [
        AnalyticsGoal(
          id: 'goal-emergency',
          name: 'Emergency Fund',
          targetMinor: 150000000,
          currentMinor: 100000000,
          currencyCode: 'LKR',
          colorValue: 0xFF38BDF8,
        ),
        AnalyticsGoal(
          id: 'goal-trip',
          name: 'Vacation',
          targetMinor: 25000000,
          currentMinor: 20000000,
          currencyCode: 'LKR',
          colorValue: 0xFFF59E0B,
        ),
      ],
      goalContributions: [
        AnalyticsGoalContribution(
          id: 'c1',
          goalId: 'goal-emergency',
          amountMinor: 25000000,
          currencyCode: 'LKR',
          contributedAtUtcMs: utcMsForLocalDate(2026, 9, 10),
        ),
        AnalyticsGoalContribution(
          id: 'c2',
          goalId: 'goal-trip',
          amountMinor: 10000000,
          currencyCode: 'LKR',
          contributedAtUtcMs: utcMsForLocalDate(2026, 10, 10),
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapApp(
        GoalSavingsAnalyticsScreen(
          dataSource: source,
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('LKR 1,200,000'), findsNWidgets(2));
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
