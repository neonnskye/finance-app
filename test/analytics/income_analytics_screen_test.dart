import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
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
          repository: AnalyticsRepository(
            dataSource: const FakeAnalyticsDataSource(),
          ),
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Income Analytics'), findsOneWidget);
    expect(find.text('Monthly : Oct 2026'), findsOneWidget);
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
      accounts: const <AccountModel>[
        AccountModel(
          id: 'a1',
          name: 'Primary',
          type: 'bank',
          currencyCode: 'LKR',
          isPrimary: true,
        ),
      ],
      income: <IncomeEntry>[
        IncomeEntry(
          id: 't1',
          accountId: 'a1',
          method: 'salary',
          amount: 20000000,
          receivedAt: DateTime.utc(2026, 9, 25, 12),
        ),
        IncomeEntry(
          id: 't2',
          accountId: 'a1',
          method: 'freelance',
          amount: 5000000,
          receivedAt: DateTime.utc(2026, 10, 4, 12),
        ),
      ],
    );

    await tester.pumpWidget(
      _wrapApp(
        IncomeAnalyticsScreen(
          repository: AnalyticsRepository(dataSource: source),
          clock: fixedAnalyticsClock,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('LKR 250,000'), findsOneWidget);
    expect(find.text('All (2)'), findsOneWidget);

    await tester.tap(find.text('Freelance').first);
    await tester.pumpAndSettle();

    expect(find.text('LKR 50,000'), findsNWidgets(2));
  });
}
