import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/domain/models/analytics_transaction.dart';
import 'package:finance_app/features/analytics/ui/views/income_analytics_screen.dart';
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
  testWidgets('renders empty Income Analytics state without dummy data', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapApp(
        IncomeAnalyticsScreen(
          dataSource: const FakeAnalyticsDataSource(),
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Income Analytics'), findsOneWidget);
    expect(find.text('Monthly : 2026'), findsOneWidget);
    expect(find.text('LKR 0'), findsNWidgets(2));
    expect(find.text('All (0)'), findsOneWidget);
    expect(
      find.text('No income recorded for this period yet.'),
      findsOneWidget,
    );
    expect(
      find.text('No income streams found in this period.'),
      findsOneWidget,
    );
  });

  testWidgets('filters income streams dynamically when pills are tapped', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final FakeAnalyticsDataSource source = FakeAnalyticsDataSource(
      categories: const [
        AnalyticsCategory(
          id: 'cat-salary',
          name: 'Salary',
          type: AnalyticsTransactionType.income,
          colorValue: 0xFF95EE22,
        ),
        AnalyticsCategory(
          id: 'cat-freelance',
          name: 'Freelance',
          type: AnalyticsTransactionType.income,
          colorValue: 0xFFA855F7,
        ),
      ],
      transactions: [
        AnalyticsTransaction(
          id: 't1',
          accountId: 'a1',
          categoryId: 'cat-salary',
          type: AnalyticsTransactionType.income,
          amountMinor: 20000000,
          currencyCode: 'LKR',
          merchant: 'Employer',
          occurredAtUtcMs: utcMsForLocalDate(2026, 9, 25),
        ),
        AnalyticsTransaction(
          id: 't2',
          accountId: 'a1',
          categoryId: 'cat-freelance',
          type: AnalyticsTransactionType.income,
          amountMinor: 5000000,
          currencyCode: 'LKR',
          merchant: 'Client',
          occurredAtUtcMs: utcMsForLocalDate(2026, 10, 4),
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapApp(
        IncomeAnalyticsScreen(dataSource: source, clock: fixedAnalyticsClock),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('LKR 250,000'), findsNWidgets(2));
    expect(find.text('All (2)'), findsOneWidget);
    expect(find.text('All Income'), findsOneWidget);

    await tester.tap(find.text('Freelance').first);
    await tester.pumpAndSettle();

    expect(find.text('LKR 50,000'), findsNWidgets(2));
  });
}
