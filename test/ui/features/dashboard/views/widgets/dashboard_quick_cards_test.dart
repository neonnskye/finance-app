import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/dashboard/views/widgets/dashboard_quick_cards.dart';
import 'package:finance_app/ui/features/ocr/views/receipt_scan_view.dart';

Widget _buildQuickCardsTestApp({
  required VoidCallback onQuickAddTap,
  VoidCallback? onScanTap,
}) {
  return MaterialApp(
    theme: buildAppTheme(colorScheme: fallbackColorScheme(brightness: .dark)),
    home: Scaffold(
      body: Padding(
        padding: const .all(AppSpacing.md),
        child: DashboardQuickCards(
          goalName: 'Emergency Fund',
          goalCurrentLabel: 'LKR 10,000',
          goalTargetLabel: '/ 50,000',
          goalProgress: 0.2,
          onQuickAddTap: onQuickAddTap,
          onScanTap: onScanTap,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'tapping camera button invokes onScanTap and does not invoke onQuickAddTap',
    (WidgetTester tester) async {
      int quickAddCount = 0;
      int scanCount = 0;

      await tester.pumpWidget(
        _buildQuickCardsTestApp(
          onQuickAddTap: () => quickAddCount++,
          onScanTap: () => scanCount++,
        ),
      );

      final Finder cameraButton = find.byTooltip('Scan receipt');
      expect(cameraButton, findsOneWidget);

      await tester.tap(cameraButton);
      await tester.pump();

      expect(scanCount, 1);
      expect(quickAddCount, 0);
    },
  );

  testWidgets(
    'tapping quick add card invokes onQuickAddTap and does not invoke onScanTap',
    (WidgetTester tester) async {
      int quickAddCount = 0;
      int scanCount = 0;

      await tester.pumpWidget(
        _buildQuickCardsTestApp(
          onQuickAddTap: () => quickAddCount++,
          onScanTap: () => scanCount++,
        ),
      );

      await tester.tap(find.text('Quick Add Transaction'));
      await tester.pump();

      expect(quickAddCount, 1);
      expect(scanCount, 0);
    },
  );

  testWidgets(
    'omitting onScanTap hides camera button while card tap still works',
    (WidgetTester tester) async {
      int quickAddCount = 0;

      await tester.pumpWidget(
        _buildQuickCardsTestApp(onQuickAddTap: () => quickAddCount++),
      );

      expect(find.byTooltip('Scan receipt'), findsNothing);

      await tester.tap(find.text('Quick Add Transaction'));
      await tester.pump();

      expect(quickAddCount, 1);
    },
  );

  testWidgets(
    'tapping camera button in DashboardView navigates to ReceiptScanView',
    (WidgetTester tester) async {
      final InMemoryAccountRepository accountRepository =
          InMemoryAccountRepository();
      final InMemoryTransactionRepository transactionRepository =
          InMemoryTransactionRepository(
            accountRepository: accountRepository,
            pendingSmsRepository: InMemoryPendingSmsRepository(),
            initialTransactions: const [],
          );
      final AccountsViewModel accountsViewModel = AccountsViewModel(
        accountRepository: accountRepository,
      );
      await accountsViewModel.loadAccounts();
      final DashboardViewModel dashboardViewModel = DashboardViewModel(
        transactionRepository: transactionRepository,
      );
      await dashboardViewModel.loadTransactions();
      addTearDown(() {
        dashboardViewModel.dispose();
        accountsViewModel.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(
            colorScheme: fallbackColorScheme(brightness: .dark),
          ),
          home: DashboardView(
            dashboardViewModel: dashboardViewModel,
            accountsViewModel: accountsViewModel,
          ),
        ),
      );

      await tester.tap(find.byTooltip('Scan receipt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(ReceiptScanView), findsOneWidget);
      expect(find.text('Scan Receipt'), findsOneWidget);
    },
  );
}
