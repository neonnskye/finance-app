import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/ui/view_models/sms_parser_demo_view_model.dart';
import 'package:finance_app/sms_parser/ui/views/sms_parser_demo_screen.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';

Widget _buildApp(SmsParserDemoViewModel viewModel) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: SmsParserDemoScreen(viewModel: viewModel),
  );
}

void main() {
  final DateTime fixedNow = DateTime(2026, 11, 25, 12, 0);

  testWidgets('parses selected sample and resets back to selection state', (
    WidgetTester tester,
  ) async {
    final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
      validator: SmsTransactionValidator(clock: () => fixedNow),
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_buildApp(viewModel));

    expect(find.text('SMS Parser Demo'), findsOneWidget);
    expect(find.text('Parse SMS'), findsOneWidget);

    await tester.tap(find.text('Parse SMS'));
    await tester.pumpAndSettle();

    expect(find.text('Extracted Transaction'), findsOneWidget);
    expect(find.text('LKR 4,850.00'), findsOneWidget);
    expect(find.text('Ready for Review Stage'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Extracted Transaction'), findsNothing);
    expect(find.text('Ready for Review Stage'), findsNothing);
  });

  testWidgets('fits a phone-sized viewport without overflow', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
      validator: SmsTransactionValidator(clock: () => fixedNow),
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_buildApp(viewModel));
    await tester.tap(find.text('Parse SMS'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Extracted Transaction'), findsOneWidget);
  });
}
