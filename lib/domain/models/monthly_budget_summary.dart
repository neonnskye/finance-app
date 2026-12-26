import 'category.dart';
import 'currency.dart';

/// Formats a calendar `(year, month)` pair into the canonical sortable month
/// identifier (`YYYY-MM`, e.g., `'2026-12'`).
///
/// Throws a [RangeError] if [year] is non-positive or [month] is outside
/// `1..12`.
String formatBudgetMonthKey(int year, int month) {
  RangeError.checkValueInInterval(month, 1, 12, 'month');
  if (year < 1 || year > 9999) {
    throw RangeError.range(year, 1, 9999, 'year');
  }
  return '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}';
}

/// Formats [date] into its canonical `'YYYY-MM'` budget month key.
String budgetMonthKeyFromDate(DateTime date) =>
    formatBudgetMonthKey(date.year, date.month);

/// Persisted snapshot of one calendar month's zero-based budget plan:
/// planned monthly income, per-category variable allocations, and fixed
/// monthly bills.
class MonthlyBudgetPlanSnapshot {
  /// Creates a [MonthlyBudgetPlanSnapshot].
  MonthlyBudgetPlanSnapshot({
    required this.year,
    required this.month,
    required this.currency,
    this.monthlyIncomeMinor,
    Map<String, int> categoryAllocationsMinor = const <String, int>{},
    List<FixedBillBudgetItem> fixedBills = const <FixedBillBudgetItem>[],
  }) : assert(month >= 1 && month <= 12, 'month must be in 1..12'),
       assert(
         monthlyIncomeMinor == null || monthlyIncomeMinor >= 0,
         'monthlyIncomeMinor must be non-negative',
       ),
       categoryAllocationsMinor = Map<String, int>.unmodifiable(
         categoryAllocationsMinor,
       ),
       fixedBills = List<FixedBillBudgetItem>.unmodifiable(fixedBills);

  /// Canonical `'YYYY-MM'` identifier for this monthly budget plan.
  String get monthKey => formatBudgetMonthKey(year, month);

  final int year;
  final int month;
  final Currency currency;

  /// Explicitly saved monthly income in integer minor units, or `null` when
  /// not yet set for this month.
  final int? monthlyIncomeMinor;

  /// Saved per-category variable allocation caps in integer minor units keyed
  /// by `CategoryItem.id`.
  final Map<String, int> categoryAllocationsMinor;

  /// Saved fixed monthly bills for this calendar month.
  final List<FixedBillBudgetItem> fixedBills;
}

/// Fallback default monthly category budget allocations and fixed bills
/// (in integer minor units) used in legacy in-memory ViewModel configurations
/// when no `BudgetRepository` is attached.
abstract final class BudgetAllocationDefaults {
  /// Default per-category monthly limits in integer minor units (LKR cents).
  static const Map<String, int> defaultMonthlyCategoryLimitsMinor =
      <String, int>{
        'bills': 3000000, // LKR 30,000.00
        'groceries': 2500000, // LKR 25,000.00
        'transport': 1500000, // LKR 15,000.00
        'dining': 1500000, // LKR 15,000.00
        'shopping': 1000000, // LKR 10,000.00
        'education': 1500000, // LKR 15,000.00
      };

  /// Resolves the assigned monthly budget limit in minor units for [categoryId].
  static int limitForCategory(
    String categoryId, {
    Map<String, int>? overrides,
  }) {
    final Map<String, int> source =
        overrides ?? defaultMonthlyCategoryLimitsMinor;
    final int raw = source[categoryId] ?? 0;
    return raw < 0 ? 0 : raw;
  }

  /// Fallback default fixed monthly bill entries used in legacy in-memory
  /// configurations when no `BudgetRepository` is attached.
  static const List<FixedBillBudgetItem> defaultFixedBills =
      <FixedBillBudgetItem>[
        FixedBillBudgetItem(
          id: 'fixed_rent',
          name: 'Apartment Rent',
          iconName: 'apartment',
          colorHex: '#2563EB',
          badgeBackgroundHex: '#DBEAFE',
          iconColorHex: '#1D4ED8',
          amountMinor: 12000000, // LKR 120,000.00
        ),
        FixedBillBudgetItem(
          id: 'fixed_utilities',
          name: 'CEB Electricity & Water',
          iconName: 'bolt',
          colorHex: '#FBBF24',
          badgeBackgroundHex: '#FEF3C7',
          iconColorHex: '#D97706',
          amountMinor: 4500000, // LKR 45,000.00
        ),
        FixedBillBudgetItem(
          id: 'fixed_telecom',
          name: 'Dialog & Insurance',
          iconName: 'payments',
          colorHex: '#E11D48',
          badgeBackgroundHex: '#FFE4E6',
          iconColorHex: '#E11D48',
          amountMinor: 2500000, // LKR 25,000.00
        ),
      ];
}

/// Immutable fixed monthly bill budget item shown on the Budget Setup screen.
class FixedBillBudgetItem {
  /// Creates a [FixedBillBudgetItem].
  const FixedBillBudgetItem({
    required this.id,
    required this.name,
    required this.iconName,
    required this.colorHex,
    required this.badgeBackgroundHex,
    required this.iconColorHex,
    required this.amountMinor,
    this.billerName = '',
    this.dueDayOfMonth = 1,
    this.categoryLabel = 'Other',
  }) : assert(amountMinor >= 0, 'amountMinor must be non-negative'),
       assert(
         dueDayOfMonth >= 1 && dueDayOfMonth <= 31,
         'dueDayOfMonth must be between 1 and 31',
       );

  final String id;
  final String name;
  final String iconName;
  final String colorHex;
  final String badgeBackgroundHex;
  final String iconColorHex;
  final int amountMinor;
  final String billerName;
  final int dueDayOfMonth;
  final String categoryLabel;

  /// Returns a copy with an updated [amountMinor].
  FixedBillBudgetItem copyWith({
    int? amountMinor,
    String? billerName,
    int? dueDayOfMonth,
    String? categoryLabel,
  }) {
    return FixedBillBudgetItem(
      id: id,
      name: name,
      iconName: iconName,
      colorHex: colorHex,
      badgeBackgroundHex: badgeBackgroundHex,
      iconColorHex: iconColorHex,
      amountMinor: amountMinor ?? this.amountMinor,
      billerName: billerName ?? this.billerName,
      dueDayOfMonth: dueDayOfMonth ?? this.dueDayOfMonth,
      categoryLabel: categoryLabel ?? this.categoryLabel,
    );
  }
}

/// Selectable category and icon preset for the Add Fixed Bill screen
/// (`03A - Add Fixed Bill`).
class FixedBillCategoryPreset {
  /// Creates a [FixedBillCategoryPreset].
  const FixedBillCategoryPreset({
    required this.id,
    required this.label,
    required this.iconName,
    required this.colorHex,
    required this.badgeBackgroundHex,
    required this.iconColorHex,
  });

  final String id;
  final String label;
  final String iconName;
  final String colorHex;
  final String badgeBackgroundHex;
  final String iconColorHex;
}

/// Shared presets for `03A - Add Fixed Bill` so category/icon definitions live
/// in one place rather than being hardcoded inside UI widgets.
abstract final class FixedBillPresets {
  /// Default due day of the month shown in `03A - Add Fixed Bill`.
  static const int defaultDueDayOfMonth = 5;

  /// Valid day-of-month range (`1..31`).
  static const int minDueDayOfMonth = 1;
  static const int maxDueDayOfMonth = 31;

  /// Six category & icon options matching `03A - Add Fixed Bill.png` in order.
  static const List<FixedBillCategoryPreset> options =
      <FixedBillCategoryPreset>[
        FixedBillCategoryPreset(
          id: 'internet',
          label: 'Internet',
          iconName: 'wifi',
          colorHex: '#38BDF8',
          badgeBackgroundHex: '#0E2A38',
          iconColorHex: '#38BDF8',
        ),
        FixedBillCategoryPreset(
          id: 'insurance',
          label: 'Insurance',
          iconName: 'shield',
          colorHex: '#A78BFA',
          badgeBackgroundHex: '#24183D',
          iconColorHex: '#A78BFA',
        ),
        FixedBillCategoryPreset(
          id: 'rent',
          label: 'Rent',
          iconName: 'apartment',
          colorHex: '#60A5FA',
          badgeBackgroundHex: '#15253F',
          iconColorHex: '#60A5FA',
        ),
        FixedBillCategoryPreset(
          id: 'medicine',
          label: 'Medicine',
          iconName: 'medical_services',
          colorHex: '#2DD4BF',
          badgeBackgroundHex: '#0F2E2B',
          iconColorHex: '#2DD4BF',
        ),
        FixedBillCategoryPreset(
          id: 'phone',
          label: 'Phone',
          iconName: 'phone',
          colorHex: '#F87171',
          badgeBackgroundHex: '#3B181C',
          iconColorHex: '#F87171',
        ),
        FixedBillCategoryPreset(
          id: 'other',
          label: 'Other',
          iconName: 'more_horiz',
          colorHex: '#94A3B8',
          badgeBackgroundHex: '#1E293B',
          iconColorHex: '#CBD5E1',
        ),
      ];
}

/// Outcome returned by [MonthlyBudgetViewModel.addFixedBill].
class AddFixedBillResult {
  /// Creates a successful [AddFixedBillResult].
  const AddFixedBillResult.success(this.bill) : errorMessage = null;

  /// Creates a failed [AddFixedBillResult] with a user-facing reason.
  const AddFixedBillResult.failure(this.errorMessage) : bill = null;

  /// Newly added fixed bill when [isSuccess] is `true`.
  final FixedBillBudgetItem? bill;

  /// Validation error message when [isSuccess] is `false`.
  final String? errorMessage;

  /// Whether adding the fixed bill succeeded.
  bool get isSuccess => bill != null && errorMessage == null;
}

/// Immutable monthly spending and remaining budget breakdown for one expense
/// category.
class CategoryBudgetProgress {
  /// Creates a [CategoryBudgetProgress].
  const CategoryBudgetProgress({
    required this.category,
    required this.assignedMinor,
    required this.usedMinor,
    this.transactionCount = 0,
  }) : assert(assignedMinor >= 0, 'assignedMinor must be non-negative'),
       assert(usedMinor >= 0, 'usedMinor must be non-negative'),
       assert(transactionCount >= 0, 'transactionCount must be non-negative');

  /// Backing database category metadata (name, icon, colors).
  final CategoryItem category;

  /// Assigned monthly budget cap in integer minor units.
  final int assignedMinor;

  /// Total debit spending recorded in this category for the selected month.
  final int usedMinor;

  /// Number of expense transactions recorded in this category for the month.
  final int transactionCount;

  /// Remaining budget in minor units (`assignedMinor - usedMinor`).
  /// Negative when spending exceeds [assignedMinor].
  int get availableMinor => assignedMinor - usedMinor;

  /// Whether spending exceeds the assigned budget cap.
  bool get isOverBudget => usedMinor > assignedMinor;

  /// Amount exceeded above [assignedMinor], or `0` when within budget.
  int get overBudgetMinor => isOverBudget ? usedMinor - assignedMinor : 0;

  /// Progress fraction in `[0.0, 1.0]` representing `usedMinor / assignedMinor`.
  double get progress {
    if (assignedMinor <= 0) {
      return usedMinor > 0 ? 1.0 : 0.0;
    }
    return (usedMinor / assignedMinor).clamp(0.0, 1.0);
  }
}

/// Explicit zero-based budgeting state for a monthly budget period.
enum ZeroBasedBudgetState {
  /// No valid positive monthly income has been configured or recorded yet.
  needsIncome,

  /// Valid monthly income exists, but unallocated income remains.
  underAllocated,

  /// Valid monthly income exists and Total Assigned equals Monthly Income.
  balanced,

  /// Total Assigned exceeds Monthly Income (`remainingToAllocateMinor < 0`).
  overAllocated,
}

/// Immutable monthly budget overview computed from real persisted transactions,
/// database-backed categories, and fixed monthly bills for a specific calendar
/// month.
class MonthlyBudgetSummary {
  /// Creates a [MonthlyBudgetSummary].
  ///
  /// [totalAssignedMinor] represents the unified Total Assigned across both
  /// variable expense categories ([variableAssignedMinor]) and fixed monthly
  /// bills ([fixedBillsMinor]). When [variableAssignedMinor] is omitted, it is
  /// derived as `totalAssignedMinor - fixedBillsMinor` for backwards
  /// compatibility.
  const MonthlyBudgetSummary({
    required this.year,
    required this.month,
    required this.currency,
    required this.totalIncomeMinor,
    required this.totalAssignedMinor,
    required this.totalUsedMinor,
    required this.categories,
    this.fixedBillsMinor = 0,
    int? variableAssignedMinor,
  }) : variableAssignedMinor =
           variableAssignedMinor ?? (totalAssignedMinor - fixedBillsMinor),
       assert(month >= 1 && month <= 12, 'month must be in 1..12'),
       assert(totalIncomeMinor >= 0, 'totalIncomeMinor must be non-negative'),
       assert(
         totalAssignedMinor >= 0,
         'totalAssignedMinor must be non-negative',
       ),
       assert(fixedBillsMinor >= 0, 'fixedBillsMinor must be non-negative'),
       assert(totalUsedMinor >= 0, 'totalUsedMinor must be non-negative');

  /// Calendar year of the selected budget period.
  final int year;

  /// Calendar month (`1..12`) of the selected budget period.
  final int month;

  /// Display currency matching the user's primary account currency.
  final Currency currency;

  /// Total monthly income in integer minor units (planned or recorded credits).
  final int totalIncomeMinor;

  /// Unified Total Assigned in integer minor units
  /// (`variableAssignedMinor + fixedBillsMinor`).
  final int totalAssignedMinor;

  /// Sum of assigned limits across variable expense categories (including
  /// savings, investments, and debt repayment categories) in minor units.
  final int variableAssignedMinor;

  /// Sum of fixed monthly bills in integer minor units, counted exactly once.
  final int fixedBillsMinor;

  /// Total debit (expense) transactions recorded in this month in minor units.
  final int totalUsedMinor;

  /// Ordered per-category budget progress entries.
  final List<CategoryBudgetProgress> categories;

  /// First day of the selected calendar month.
  DateTime get monthDate => DateTime(year, month, 1);

  /// Remaining spendable budget across assigned allocations
  /// (`totalAssignedMinor - totalUsedMinor`).
  int get totalAvailableMinor => totalAssignedMinor - totalUsedMinor;

  /// Unallocated portion of monthly income in integer minor units.
  ///
  /// Returns `0` when [totalIncomeMinor] is `0` (see
  /// [ZeroBasedBudgetState.needsIncome]) so missing income does not surface a
  /// misleading negative balance. When a positive monthly income exists,
  /// returns the exact signed difference `totalIncomeMinor - totalAssignedMinor`
  /// without clamping over-allocation to zero.
  int get unassignedMinor =>
      totalIncomeMinor <= 0 ? 0 : totalIncomeMinor - totalAssignedMinor;

  /// Zero-based budgeting readiness state for this month.
  ZeroBasedBudgetState get zeroBasedBudgetState {
    if (totalIncomeMinor <= 0) {
      return ZeroBasedBudgetState.needsIncome;
    }
    final int remaining = totalIncomeMinor - totalAssignedMinor;
    if (remaining > 0) {
      return ZeroBasedBudgetState.underAllocated;
    }
    if (remaining == 0) {
      return ZeroBasedBudgetState.balanced;
    }
    return ZeroBasedBudgetState.overAllocated;
  }

  /// Whether this month satisfies strict zero-based balance
  /// (`totalIncomeMinor > 0` and `totalAssignedMinor == totalIncomeMinor`).
  bool get isZeroBasedBalanced =>
      zeroBasedBudgetState == ZeroBasedBudgetState.balanced;

  /// Whether overall spending exceeds total assigned budget.
  bool get isOverBudget => totalUsedMinor > totalAssignedMinor;

  /// Overall budget utilization ratio in `[0.0, 1.0]`.
  double get usedProgress {
    if (totalAssignedMinor <= 0) {
      return totalUsedMinor > 0 ? 1.0 : 0.0;
    }
    return (totalUsedMinor / totalAssignedMinor).clamp(0.0, 1.0);
  }

  /// Whether any income or expense transaction exists in this month.
  bool get hasActivity => totalIncomeMinor > 0 || totalUsedMinor > 0;
}

/// Budget category grouping shown on Create / Edit Budget Category screens.
enum BudgetCategoryGroup {
  bills('Bills'),
  needs('Needs'),
  wants('Wants'),
  savings('Savings'),
  investments('Investments'),
  debt('Debt Repayments'),
  custom('Custom');

  const BudgetCategoryGroup(this.label);

  /// User-facing chip label.
  final String label;

  /// Resolves a stored [CategoryItem.subtitle] back to a [BudgetCategoryGroup],
  /// defaulting to [BudgetCategoryGroup.needs] for legacy seed categories.
  static BudgetCategoryGroup fromSubtitle(String subtitle) {
    final String normalized = subtitle.trim().toLowerCase();
    for (final BudgetCategoryGroup group in BudgetCategoryGroup.values) {
      if (group.label.toLowerCase() == normalized) {
        return group;
      }
    }
    return BudgetCategoryGroup.needs;
  }
}

/// Selectable icon option for budget category creation, preserving the six
/// icons from the Figma `02A - Create Budget Category` design.
class BudgetCategoryIconOption {
  /// Creates a [BudgetCategoryIconOption].
  const BudgetCategoryIconOption({
    required this.iconName,
    required this.semanticLabel,
    required this.accentHex,
    required this.badgeBackgroundHex,
  });

  /// Persisted icon identifier mapped by [categoryIconFromName].
  final String iconName;

  /// Accessible label for screen readers and widget tests.
  final String semanticLabel;

  /// Icon accent color hex used on the picker tile.
  final String accentHex;

  /// Soft badge background hex used behind the icon.
  final String badgeBackgroundHex;
}

/// Selectable color swatch option for budget category creation.
class BudgetCategoryColorOption {
  /// Creates a [BudgetCategoryColorOption].
  const BudgetCategoryColorOption({
    required this.name,
    required this.colorHex,
    required this.badgeBackgroundHex,
    required this.iconColorHex,
  });

  /// Accessible swatch name.
  final String name;

  /// Primary accent hex persisted on [CategoryItem.colorHex].
  final String colorHex;

  /// Tinted badge background hex persisted on [CategoryItem.badgeBackgroundHex].
  final String badgeBackgroundHex;

  /// High-contrast icon tint hex persisted on [CategoryItem.iconColorHex].
  final String iconColorHex;
}

/// Shared presets for the Create Budget Category screen so icon and color
/// definitions live in one place rather than being hardcoded inside widgets.
abstract final class BudgetCategoryPresets {
  /// Six icons matching `02A - Create Budget Category.png` in exact order.
  static const List<BudgetCategoryIconOption> iconOptions =
      <BudgetCategoryIconOption>[
        BudgetCategoryIconOption(
          iconName: 'school',
          semanticLabel: 'Education icon',
          accentHex: '#D97706',
          badgeBackgroundHex: '#FEF3C7',
        ),
        BudgetCategoryIconOption(
          iconName: 'receipt_long',
          semanticLabel: 'Bills icon',
          accentHex: '#6D28D9',
          badgeBackgroundHex: '#EDE9FE',
        ),
        BudgetCategoryIconOption(
          iconName: 'shopping_cart',
          semanticLabel: 'Groceries icon',
          accentHex: '#EA580C',
          badgeBackgroundHex: '#FFEDD5',
        ),
        BudgetCategoryIconOption(
          iconName: 'directions_transit',
          semanticLabel: 'Transport icon',
          accentHex: '#334155',
          badgeBackgroundHex: '#E2E8F0',
        ),
        BudgetCategoryIconOption(
          iconName: 'savings',
          semanticLabel: 'Savings icon',
          accentHex: '#0284C7',
          badgeBackgroundHex: '#E0F2FE',
        ),
        BudgetCategoryIconOption(
          iconName: 'shopping_bag',
          semanticLabel: 'Shopping icon',
          accentHex: '#16A34A',
          badgeBackgroundHex: '#DCFCE7',
        ),
      ];

  /// Six color swatches matching `02A - Create Budget Category.png` adapted to
  /// Dhare's dark NewUI palette.
  static const List<BudgetCategoryColorOption> colorOptions =
      <BudgetCategoryColorOption>[
        BudgetCategoryColorOption(
          name: 'Lime',
          colorHex: '#8DF02B',
          badgeBackgroundHex: '#233312',
          iconColorHex: '#8DF02B',
        ),
        BudgetCategoryColorOption(
          name: 'Amber',
          colorHex: '#F59E0B',
          badgeBackgroundHex: '#33250B',
          iconColorHex: '#FBBF24',
        ),
        BudgetCategoryColorOption(
          name: 'Sky',
          colorHex: '#38BDF8',
          badgeBackgroundHex: '#0E2A38',
          iconColorHex: '#38BDF8',
        ),
        BudgetCategoryColorOption(
          name: 'Purple',
          colorHex: '#8B5CF6',
          badgeBackgroundHex: '#24183D',
          iconColorHex: '#A78BFA',
        ),
        BudgetCategoryColorOption(
          name: 'Coral',
          colorHex: '#F87171',
          badgeBackgroundHex: '#3B181C',
          iconColorHex: '#F87171',
        ),
        BudgetCategoryColorOption(
          name: 'Slate',
          colorHex: '#94A3B8',
          badgeBackgroundHex: '#1E293B',
          iconColorHex: '#CBD5E1',
        ),
      ];
}

/// Outcome returned by [MonthlyBudgetViewModel.createBudgetCategory].
class CreateBudgetCategoryResult {
  /// Creates a successful [CreateBudgetCategoryResult].
  const CreateBudgetCategoryResult.success(this.category) : errorMessage = null;

  /// Creates a failed [CreateBudgetCategoryResult] with a user-facing reason.
  const CreateBudgetCategoryResult.failure(this.errorMessage) : category = null;

  /// Created category when [isSuccess] is `true`.
  final CategoryItem? category;

  /// Validation or persistence error message when [isSuccess] is `false`.
  final String? errorMessage;

  /// Whether creation succeeded.
  bool get isSuccess => category != null && errorMessage == null;
}
