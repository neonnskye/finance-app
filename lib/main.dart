import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/database/app_database.dart';
import 'data/repositories/account_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/category_repository.dart';
import 'data/repositories/learned_sms_template_repository.dart';
import 'data/repositories/pending_sms_repository.dart';
import 'data/repositories/sms_account_mapping_repository.dart';
import 'data/repositories/sms_sync_settings_repository.dart';
import 'data/repositories/transaction_repository.dart';
import 'features/analytics/data/notifications/daily_log_reminder_service.dart';
import 'features/analytics/data/sources/analytics_data_source.dart';
import 'features/analytics/data/sources/drift_analytics_data_source.dart';
import 'features/analytics/ui/providers/analytics_preferences_controller.dart';
import 'features/analytics/ui/providers/analytics_reference_date_provider.dart';
import 'sms_parser/domain/models/llm_sms_interpretation.dart';
import 'sms_parser/domain/services/llm_sms_api_client.dart';
import 'sms_parser/domain/services/llm_sms_interpreter.dart';
import 'sms_parser/domain/services/local_sms_template_matcher.dart';
import 'sms_parser/domain/services/reviewed_llm_template_learner.dart';
import 'sms_parser/domain/services/sms_notification_source.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/features/accounts/view_models/accounts_view_model.dart';
import 'ui/features/auth/view_models/auth_view_model.dart';
import 'ui/features/auth/views/login_view.dart';
import 'ui/features/auth/views/signup_view.dart';
import 'ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'ui/features/dashboard/views/dashboard_view.dart';
import 'ui/features/profile/view_models/profile_view_model.dart';
import 'ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'ui/features/transactions/view_models/transactions_view_model.dart';

const String _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String _supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
const String _supabaseRedirectUrl = String.fromEnvironment(
  'SUPABASE_REDIRECT_URL',
  defaultValue: 'io.supabase.financeapp://login-callback',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final bool hasSupabaseConfig =
      _supabaseUrl.trim().isNotEmpty && _supabaseAnonKey.trim().isNotEmpty;
  if (hasSupabaseConfig) {
    await Supabase.initialize(
      url: _supabaseUrl.trim(),
      publishableKey: _supabaseAnonKey.trim(),
    );
  }
  runApp(MyApp(useSupabaseAuth: hasSupabaseConfig));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.useSupabaseAuth = false});

  final bool useSupabaseAuth;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final AppDatabase _database;
  late final AuthRepository _authRepository;
  late final AuthViewModel _authViewModel;
  late final AccountRepository _accountRepository;
  late final CategoryRepository _categoryRepository;
  late final TransactionRepository _transactionRepository;
  late final PendingSmsRepository _pendingSmsRepository;
  late final SmsAccountMappingRepository _mappingRepository;
  late final SmsSyncSettingsRepository _settingsRepository;
  late final LearnedSmsTemplateRepository _learnedTemplateRepository;
  late final SmsNotificationSource _notificationSource;
  late final AccountsViewModel _accountsViewModel;
  late final DashboardViewModel _dashboardViewModel;
  late final TransactionsViewModel _transactionsViewModel;
  late final SmsSyncCoordinator _smsSyncCoordinator;
  late final ProfileViewModel _profileViewModel;
  late final AppLifecycleListener _lifecycleListener;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<String?>? _reminderTapSubscription;

  @override
  void initState() {
    super.initState();
    _database = AppDatabase();
    AnalyticsDataSourceProvider.override(
      DriftAnalyticsDataSource(database: _database),
    );
    analyticsReferenceDateProvider.useMockDatasetReferenceDate = false;
    unawaited(analyticsPreferencesController.load());
    unawaited(DailyLogReminderServiceProvider.instance.initializeTapHandling());
    _reminderTapSubscription = DailyLogReminderServiceProvider
        .instance
        .onNotificationTapped
        .listen((_) {
          _navigatorKey.currentState?.popUntil((Route<dynamic> r) => r.isFirst);
        });
    _authRepository = widget.useSupabaseAuth
        ? SupabaseAuthRepository(
            client: Supabase.instance.client,
            mobileRedirectUrl: _supabaseRedirectUrl,
          )
        : InMemoryAuthRepository();
    _authViewModel = AuthViewModel(authRepository: _authRepository);
    _accountRepository = DriftAccountRepository(database: _database);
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
      authViewModel: _authViewModel,
    );
    _lifecycleListener = AppLifecycleListener(
      onResume: () => unawaited(_smsSyncCoordinator.onAppResumed()),
    );

    unawaited(_authViewModel.initialize());
    unawaited(_accountsViewModel.loadAccounts());
    unawaited(_dashboardViewModel.loadCategories());
    unawaited(_dashboardViewModel.loadTransactions());
    unawaited(_transactionsViewModel.loadTransactions());
    unawaited(_smsSyncCoordinator.initialize());
  }

  Future<void> _refreshLedgerViews() async {
    await Future.wait([
      _dashboardViewModel.loadTransactions(),
      _accountsViewModel.loadAccounts(),
      _transactionsViewModel.loadTransactions(),
    ]);
  }

  @override
  void dispose() {
    unawaited(_reminderTapSubscription?.cancel());
    _lifecycleListener.dispose();
    _profileViewModel.dispose();
    _authViewModel.dispose();
    if (_authRepository is InMemoryAuthRepository) {
      _authRepository.dispose();
    }
    _smsSyncCoordinator.dispose();
    _transactionsViewModel.dispose();
    _dashboardViewModel.dispose();
    _accountsViewModel.dispose();
    AnalyticsDataSourceProvider.reset();
    unawaited(_database.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appThemeController,
      builder: (BuildContext context, Widget? child) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          title: 'Finance App',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(
            colorScheme: fallbackColorScheme(brightness: Brightness.light),
          ),
          darkTheme: buildAppTheme(
            colorScheme: fallbackColorScheme(brightness: Brightness.dark),
          ),
          themeMode: appThemeController.themeMode,
          home: ListenableBuilder(
            listenable: _authViewModel,
            builder: (BuildContext context, Widget? child) {
              if (_authViewModel.isInitializing) {
                return Scaffold(
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  body: Center(
                    child: CircularProgressIndicator(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                );
              }
              if (_authViewModel.isAuthenticated) {
                return DashboardView(
                  dashboardViewModel: _dashboardViewModel,
                  accountsViewModel: _accountsViewModel,
                  transactionsViewModel: _transactionsViewModel,
                  profileViewModel: _profileViewModel,
                  smsSyncCoordinator: _smsSyncCoordinator,
                  onSignOut: _authViewModel.signOut,
                );
              }
              return Builder(
                builder: (BuildContext authContext) {
                  return LoginView(
                    onSignIn:
                        ({
                          required String email,
                          required String password,
                          required bool rememberMe,
                        }) async {
                          await _authViewModel.signIn(
                            email: email,
                            password: password,
                          );
                        },
                    onGoogleSignIn: _authViewModel.signInWithGoogle,
                    onSkipLogin: _authViewModel.skipLoginForDev,
                    onSignUpTap: () {
                      Navigator.of(authContext).push(
                        MaterialPageRoute<void>(
                          builder: (BuildContext signUpContext) => SignUpView(
                            onGoogleSignUp: () async {
                              await _authViewModel.signInWithGoogle();
                              if (signUpContext.mounted &&
                                  _authViewModel.isAuthenticated) {
                                Navigator.of(signUpContext).pop();
                              }
                            },
                            onSignUp:
                                ({
                                  required String fullName,
                                  required String email,
                                  required String phoneNumber,
                                  required String password,
                                }) async {
                                  await _authViewModel.signUp(
                                    fullName: fullName,
                                    email: email,
                                    phoneNumber: phoneNumber,
                                    password: password,
                                  );
                                  if (signUpContext.mounted) {
                                    Navigator.of(signUpContext).pop();
                                  }
                                },
                            onSignInTap: () =>
                                Navigator.of(signUpContext).pop(),
                          ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}
