import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data/database/app_database.dart';
import 'data/repositories/account_repository.dart';
import 'data/repositories/budget_repository.dart';
import 'data/repositories/category_repository.dart';
import 'data/repositories/learned_sms_template_repository.dart';
import 'data/repositories/pending_sms_repository.dart';
import 'data/repositories/sms_account_mapping_repository.dart';
import 'data/repositories/sms_sync_settings_repository.dart';
import 'data/repositories/transaction_repository.dart';
import 'sms_parser/domain/models/llm_sms_interpretation.dart';
import 'sms_parser/domain/services/llm_sms_api_client.dart';
import 'sms_parser/domain/services/llm_sms_interpreter.dart';
import 'sms_parser/domain/services/local_sms_template_matcher.dart';
import 'sms_parser/domain/services/reviewed_llm_template_learner.dart';
import 'sms_parser/domain/services/sms_notification_source.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/features/accounts/view_models/accounts_view_model.dart';
import 'ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'ui/features/dashboard/views/dashboard_view.dart';
import 'ui/features/profile/view_models/profile_view_model.dart';
import 'ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'ui/features/transactions/view_models/transactions_view_model.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final AppDatabase _database;
  late final AccountRepository _accountRepository;
  late final BudgetRepository _budgetRepository;
  late final CategoryRepository _categoryRepository;
  late final TransactionRepository _transactionRepository;
  late final PendingSmsRepository _pendingSmsRepository;
  late final SmsAccountMappingRepository _mappingRepository;
  late final SmsSyncSettingsRepository _settingsRepository;
  late final LearnedSmsTemplateRepository _learnedTemplateRepository;
  late final SmsNotificationSource _notificationSource;
  late final AccountsViewModel _accountsViewModel;
  late final DashboardViewModel _dashboardViewModel;
  late final MonthlyBudgetViewModel _monthlyBudgetViewModel;
  late final TransactionsViewModel _transactionsViewModel;
  late final SmsSyncCoordinator _smsSyncCoordinator;
  late final ProfileViewModel _profileViewModel;
  late final AppLifecycleListener _lifecycleListener;

  /// Dark mode for now; a light-mode toggle can switch this later.
  static const ThemeMode _themeMode = ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    _database = AppDatabase();
    _accountRepository = DriftAccountRepository(database: _database);
    _budgetRepository = DriftBudgetRepository(database: _database);
    _categoryRepository = DriftCategoryRepository(database: _database);
    _transactionRepository = DriftTransactionRepository(database: _database);
    _pendingSmsRepository = DriftPendingSmsRepository(database: _database);
    _mappingRepository = DriftSmsAccountMappingRepository(database: _database);
    _settingsRepository = DriftSmsSyncSettingsRepository(database: _database);
    _learnedTemplateRepository = DriftLearnedSmsTemplateRepository(
      database: _database,
    );
    _notificationSource = const MethodChannelSmsNotificationSource();

    _accountsViewModel = AccountsViewModel(
      accountRepository: _accountRepository,
    );
    _dashboardViewModel = DashboardViewModel(
      transactionRepository: _transactionRepository,
      categoryRepository: _categoryRepository,
      accountRepository: _accountRepository,
    );
    _monthlyBudgetViewModel = MonthlyBudgetViewModel(
      transactionRepository: _transactionRepository,
      categoryRepository: _categoryRepository,
      accountRepository: _accountRepository,
      budgetRepository: _budgetRepository,
    );
    _transactionsViewModel = TransactionsViewModel(
      transactionRepository: _transactionRepository,
      onLedgerChanged: _refreshLedgerViews,
    );
    const LlmBackendConfig backendConfig = LlmBackendConfig();
    final LlmSmsApiClient llmApiClient = backendConfig.isConfigured
        ? HttpLlmSmsApiClient(config: backendConfig)
        : const NoOpLlmSmsApiClient();
    final LlmSmsInterpreter llmSmsInterpreter = LlmSmsInterpreter(
      apiClient: llmApiClient,
    );
    final ReviewedLlmTemplateLearner reviewedTemplateLearner =
        ReviewedLlmTemplateLearner(
          templateRepository: _learnedTemplateRepository,
        );

    _smsSyncCoordinator = SmsSyncCoordinator(
      notificationSource: _notificationSource,
      settingsRepository: _settingsRepository,
      mappingRepository: _mappingRepository,
      pendingSmsRepository: _pendingSmsRepository,
      transactionRepository: _transactionRepository,
      accountRepository: _accountRepository,
      localTemplateMatcher: RepositoryLocalSmsTemplateMatcher(
        templateRepository: _learnedTemplateRepository,
      ),
      learnedTemplateRepository: _learnedTemplateRepository,
      llmSmsInterpreter: llmSmsInterpreter,
      reviewedTemplateLearner: reviewedTemplateLearner,
      onLedgerChanged: _refreshLedgerViews,
    );
    _profileViewModel = ProfileViewModel(
      smsSyncCoordinator: _smsSyncCoordinator,
    );
    _lifecycleListener = AppLifecycleListener(
      onResume: () => unawaited(_smsSyncCoordinator.onAppResumed()),
    );

    unawaited(_accountsViewModel.loadAccounts());
    unawaited(_dashboardViewModel.loadCategories());
    unawaited(_dashboardViewModel.loadTransactions());
    unawaited(_monthlyBudgetViewModel.loadBudget());
    unawaited(_transactionsViewModel.loadTransactions());
    unawaited(_smsSyncCoordinator.initialize());
  }

  Future<void> _refreshLedgerViews() async {
    await Future.wait([
      _dashboardViewModel.loadTransactions(),
      _accountsViewModel.loadAccounts(),
      _monthlyBudgetViewModel.loadBudget(),
      _transactionsViewModel.loadTransactions(),
    ]);
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    _profileViewModel.dispose();
    _smsSyncCoordinator.dispose();
    _transactionsViewModel.dispose();
    _monthlyBudgetViewModel.dispose();
    _dashboardViewModel.dispose();
    _accountsViewModel.dispose();
    unawaited(_database.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Finance App',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(
        colorScheme: fallbackColorScheme(brightness: Brightness.light),
      ),
      darkTheme: buildAppTheme(
        colorScheme: fallbackColorScheme(brightness: Brightness.dark),
      ),
      themeMode: _themeMode,
      home: DashboardView(
        dashboardViewModel: _dashboardViewModel,
        accountsViewModel: _accountsViewModel,
        monthlyBudgetViewModel: _monthlyBudgetViewModel,
        transactionsViewModel: _transactionsViewModel,
        profileViewModel: _profileViewModel,
        smsSyncCoordinator: _smsSyncCoordinator,
      ),
    );
  }
}
