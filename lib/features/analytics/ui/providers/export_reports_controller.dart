import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/export/report_export_service.dart';
import '../../data/export/report_file_saver.dart';
import '../../data/models/account_model.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../data/sources/analytics_data_source.dart';
import '../../data/sources/drift_analytics_data_source.dart';
import '../../domain/analytics_constants.dart';
import '../../domain/export/analytics_report_builder.dart';
import '../../domain/export/report_export_models.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/period.dart';
import 'analytics_preferences_controller.dart';
import 'analytics_provider.dart';

/// ViewModel / Controller managing Export Reports state, live account sync,
/// period selection, and PDF / XLSX / JSON download & share flows.
class ExportReportsController extends ChangeNotifier {
  /// Creates an [ExportReportsController].
  ExportReportsController({
    AnalyticsProvider? provider,
    AnalyticsRepository? repository,
    ReportExportService? exportService,
    ReportFileSaver? fileSaver,
    Stream<List<AccountModel>>? accountsStream,
    AnalyticsPreferencesController? preferencesController,
    DateTime Function()? clock,
  }) : _provider = provider,
       _clock = clock,
       _accountsStreamOverride = accountsStream,
       _repository =
           repository ??
           provider?.repository ??
           AnalyticsRepository(
             dataSource: AnalyticsDataSourceProvider.instance,
           ),
       _preferencesController =
           preferencesController ?? analyticsPreferencesController {
    _exportService =
        exportService ??
        ReportExportService(
          repository: _repository,
          fileSaver: fileSaver,
          clock: clock,
        );
    _selectedPeriodType =
        provider?.selectedPeriod ??
        _preferencesController.preferences.defaultPeriod;
    _currencyCode =
        provider?.currencyCode ??
        AnalyticsConstants.defaultFallbackCurrencyCode;
    _anchorUtc = (provider?.referenceDateUtc ?? clock?.call() ?? DateTime.now())
        .toUtc();
    _selectedReferenceUtc = _anchorUtc;

    _subscribeToLiveAccounts();
    unawaited(loadMetadata());
    if (!_preferencesController.isLoaded) {
      unawaited(_preferencesController.load());
    }
  }

  /// Number of selectable periods in the picker (6 weeks, 6 months, 6 years).
  static const int periodOptionCount = AnalyticsConstants.defaultSeriesLength;

  final AnalyticsProvider? _provider;
  final DateTime Function()? _clock;
  final Stream<List<AccountModel>>? _accountsStreamOverride;
  final AnalyticsRepository _repository;
  final AnalyticsPreferencesController _preferencesController;
  late final ReportExportService _exportService;

  StreamSubscription<List<AccountModel>>? _accountsSubscription;
  bool _isDisposed = false;

  ReportExportFormat _selectedFormat = ReportExportFormat.pdf;
  PeriodType _selectedPeriodType = PeriodType.month;
  late DateTime _anchorUtc;
  late DateTime _selectedReferenceUtc;
  late String _currencyCode;
  String? _selectedAccountId;
  Set<ReportSection> _selectedSections = Set<ReportSection>.from(
    ReportSection.all,
  );

  List<AccountModel> _accounts = const <AccountModel>[];
  bool _isLoadingMeta = true;
  bool _isExporting = false;
  bool _isSharing = false;
  String? _errorMessage;
  SavedReportResult? _lastSavedResult;
  GeneratedReportFile? _lastGeneratedFile;

  /// Selected output format (PDF, XLSX, or JSON).
  ReportExportFormat get selectedFormat => _selectedFormat;

  /// Selected period granularity (`week`, `month`, or `year`).
  PeriodType get selectedPeriodType => _selectedPeriodType;

  /// UI enum equivalent of [selectedPeriodType].
  AnalyticsPeriod get uiPeriod => switch (_selectedPeriodType) {
    PeriodType.week => AnalyticsPeriod.weekly,
    PeriodType.month => AnalyticsPeriod.monthly,
    PeriodType.year => AnalyticsPeriod.yearly,
  };

  /// Active selected account ID, or `null` for all accounts.
  String? get selectedAccountId => _selectedAccountId;

  /// Active selected report sections.
  Set<ReportSection> get selectedSections =>
      Set<ReportSection>.unmodifiable(_selectedSections);

  /// Live-synced accounts list.
  List<AccountModel> get accounts => List<AccountModel>.unmodifiable(_accounts);

  /// Whether initial metadata/accounts are still loading.
  bool get isLoadingMeta => _isLoadingMeta;

  /// Whether a report download is currently in flight.
  bool get isExporting => _isExporting;

  /// Whether a report share action is currently in flight.
  bool get isSharing => _isSharing;

  /// Whether either download or share is running.
  bool get isBusy => _isExporting || _isSharing;

  /// Last error message, or `null`.
  String? get errorMessage => _errorMessage;

  /// Last saved download result, or `null`.
  SavedReportResult? get lastSavedResult => _lastSavedResult;

  /// Last generated report file, or `null`.
  GeneratedReportFile? get lastGeneratedFile => _lastGeneratedFile;

  /// Active period range for the chosen reference date.
  PeriodRange get activeRange =>
      PeriodHelper.rangeFor(_selectedPeriodType, _selectedReferenceUtc);

  /// Formatted active period label (e.g. `Dec 2026`).
  String get activePeriodLabel =>
      AnalyticsReportBuilder.formatActivePeriodLabel(
        _selectedPeriodType,
        activeRange,
      );

  /// Formatted 6-period window label (e.g. `Jul–Dec 2026`).
  String get windowRangeLabel {
    final List<PeriodRange> ranges = PeriodHelper.lastNPeriods(
      _selectedPeriodType,
      _selectedReferenceUtc,
      periodOptionCount,
    );
    return AnalyticsReportBuilder.formatWindowRangeLabel(
      _selectedPeriodType,
      ranges,
    );
  }

  /// Display label for the selected account filter.
  String get selectedAccountLabel {
    final String? id = _selectedAccountId;
    if (id == null) {
      return 'All Accounts';
    }
    for (final AccountModel account in _accounts) {
      if (account.id == id) {
        return account.name;
      }
    }
    return 'All Accounts';
  }

  /// Summary string describing the selected report sections count.
  String get sectionsSummaryText {
    final int selectedCount = _selectedSections.length;
    final int totalCount = ReportSection.values.length;
    if (selectedCount == totalCount) {
      return 'All $totalCount modules selected';
    }
    return '$selectedCount of $totalCount modules selected';
  }

  /// Latest 6 selectable period ranges in newest-first order.
  List<PeriodRange> get selectablePeriodRanges => PeriodHelper.lastNPeriods(
    _selectedPeriodType,
    _anchorUtc,
    periodOptionCount,
  ).reversed.toList(growable: false);

  /// Formats a [PeriodRange] for display inside the period picker sheet.
  String formatPeriodOptionTitle(PeriodRange range) =>
      AnalyticsReportBuilder.formatActivePeriodLabel(
        _selectedPeriodType,
        range,
      );

  /// Formats an account type label cleanly for the account picker sheet.
  String formatAccountTypeLabel(String rawType) =>
      AnalyticsReportBuilder.formatDisplayLabel(rawType);

  /// Loads initial accounts and resolves the latest transaction anchor date.
  Future<void> loadMetadata() async {
    try {
      final List<AccountModel> fetched = await _repository.dataSource
          .getAccounts();
      DateTime resolvedAnchor = _anchorUtc;
      if (_provider == null && _clock == null) {
        final DateTime? latest = await _repository.dataSource
            .getLatestTransactionDateUtc();
        if (latest != null) {
          resolvedAnchor = latest;
        }
      }
      if (_isDisposed) {
        return;
      }
      _anchorUtc = resolvedAnchor;
      _selectedReferenceUtc = resolvedAnchor;
      _applyAccountsUpdate(fetched);
    } catch (error) {
      if (_isDisposed) {
        return;
      }
      _isLoadingMeta = false;
      _errorMessage = 'Could not load accounts: $error';
      _notifySafe();
    }
  }

  /// Refreshes accounts before opening the account picker sheet.
  Future<void> refreshAccounts() async {
    try {
      final List<AccountModel> fresh = await _repository.dataSource
          .getAccounts();
      if (_isDisposed) {
        return;
      }
      _applyAccountsUpdate(fresh);
    } catch (_) {
      // Retain last known accounts list if refresh fails.
    }
  }

  /// Selects output [format] and invalidates stale cached artifacts.
  void selectFormat(ReportExportFormat format) {
    if (_selectedFormat == format) {
      return;
    }
    _selectedFormat = format;
    _clearExportResult();
    _notifySafe();
  }

  /// Updates the reporting granularity (Weekly / Monthly / Yearly).
  void selectPeriodGranularity(AnalyticsPeriod period) {
    final PeriodType mapped = switch (period) {
      AnalyticsPeriod.weekly => PeriodType.week,
      AnalyticsPeriod.monthly => PeriodType.month,
      AnalyticsPeriod.yearly => PeriodType.year,
    };
    if (_selectedPeriodType == mapped) {
      return;
    }
    _selectedPeriodType = mapped;
    _selectedReferenceUtc = _anchorUtc;
    _clearExportResult();
    _notifySafe();
  }

  /// Selects a specific [PeriodRange] from the 6-item period picker.
  void selectPeriodRange(PeriodRange chosen) {
    _selectedReferenceUtc = chosen.startUtc;
    _clearExportResult();
    _notifySafe();
  }

  /// Selects an account filter (`null` = All Accounts) and resolves currency.
  void selectAccount(String? accountId) {
    _selectedAccountId = accountId;
    _currencyCode = _resolveCurrencyForSelection(_accounts, accountId);
    _clearExportResult();
    _notifySafe();
  }

  /// Updates the included report sections.
  void updateSelectedSections(Set<ReportSection> updated) {
    if (updated.isEmpty) {
      return;
    }
    _selectedSections = Set<ReportSection>.from(updated);
    _clearExportResult();
    _notifySafe();
  }

  /// Generates the report in the chosen format and saves/downloads it.
  Future<void> generateAndDownload() async {
    if (isBusy) {
      return;
    }
    _isExporting = true;
    _errorMessage = null;
    _lastSavedResult = null;
    _notifySafe();

    try {
      if (!_preferencesController.isLoaded) {
        await _preferencesController.load();
      }
      final ({GeneratedReportFile file, SavedReportResult saved}) result =
          await _exportService.generateAndSave(_buildConfig());
      if (_isDisposed) {
        return;
      }
      _isExporting = false;
      _lastGeneratedFile = result.file;
      _lastSavedResult = result.saved;
      _notifySafe();
    } catch (error) {
      if (_isDisposed) {
        return;
      }
      _isExporting = false;
      _errorMessage = 'Download failed: $error';
      _notifySafe();
    }
  }

  /// Generates (or reuses cached) report and opens the platform share sheet.
  Future<void> shareReport() async {
    if (isBusy) {
      return;
    }
    _isSharing = true;
    _errorMessage = null;
    _notifySafe();

    try {
      if (!_preferencesController.isLoaded) {
        await _preferencesController.load();
      }
      final GeneratedReportFile? cached = _lastGeneratedFile;
      if (cached != null && cached.format == _selectedFormat) {
        await _exportService.shareExisting(cached);
      } else {
        final GeneratedReportFile generated = await _exportService
            .generateAndShare(_buildConfig());
        if (!_isDisposed) {
          _lastGeneratedFile = generated;
        }
      }
      if (_isDisposed) {
        return;
      }
      _isSharing = false;
      _notifySafe();
    } catch (error) {
      if (_isDisposed) {
        return;
      }
      _isSharing = false;
      _errorMessage = 'Could not share report: $error';
      _notifySafe();
    }
  }

  void _subscribeToLiveAccounts() {
    final Stream<List<AccountModel>>? stream =
        _accountsStreamOverride ?? _driftAccountsStream();
    if (stream == null) {
      return;
    }
    _accountsSubscription = stream.listen(
      (List<AccountModel> latestAccounts) {
        if (!_isDisposed) {
          _applyAccountsUpdate(latestAccounts);
        }
      },
      onError: (_) {
        // Initial one-shot load handles fallback cleanly.
      },
    );
  }

  Stream<List<AccountModel>>? _driftAccountsStream() {
    final AnalyticsDataSource source = _repository.dataSource;
    if (source is DriftAnalyticsDataSource) {
      return source.watchAccounts();
    }
    return null;
  }

  void _applyAccountsUpdate(List<AccountModel> latestAccounts) {
    final String? currentId = _selectedAccountId;
    final bool stillExists =
        currentId == null ||
        latestAccounts.any((AccountModel a) => a.id == currentId);
    final String? effectiveAccountId = stillExists ? currentId : null;
    _accounts = latestAccounts;
    _isLoadingMeta = false;
    _currencyCode = _resolveCurrencyForSelection(
      latestAccounts,
      effectiveAccountId,
    );
    if (!stillExists) {
      _selectedAccountId = null;
      _lastSavedResult = null;
      _lastGeneratedFile = null;
    }
    _notifySafe();
  }

  String _resolveCurrencyForSelection(
    List<AccountModel> accounts,
    String? accountId,
  ) {
    if (accountId != null) {
      for (final AccountModel account in accounts) {
        if (account.id == accountId) {
          final String? code = account.currencyCode?.trim();
          if (code != null && code.isNotEmpty) {
            return code.toUpperCase();
          }
        }
      }
    }
    return AccountModel.resolvePrimaryCurrencyCode(
      accounts,
      fallback: _currencyCode,
    );
  }

  ReportExportConfig _buildConfig() {
    return ReportExportConfig(
      format: _selectedFormat,
      periodType: _selectedPeriodType,
      referenceDateUtc: _selectedReferenceUtc,
      seriesLength: periodOptionCount,
      accountId: _selectedAccountId,
      currencyCode: _currencyCode,
      sections: _selectedSections,
      chartPreference: _preferencesController.preferences.mainChartStyle
          .toReportChartPreference(),
      subChartPreference: _preferencesController
          .preferences
          .subOverallChartStyle
          .toReportChartPreference(),
    );
  }

  void _clearExportResult() {
    _lastSavedResult = null;
    _lastGeneratedFile = null;
    _errorMessage = null;
  }

  void _notifySafe() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(_accountsSubscription?.cancel());
    super.dispose();
  }
}
