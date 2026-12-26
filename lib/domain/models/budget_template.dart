import 'package:material_ui/material_ui.dart';

import 'category.dart';
import 'monthly_budget_summary.dart';

/// Identifier for Dhare's built-in budget templates (`07` / `07A`–`07D`).
enum BudgetTemplateId { essential, student, family, custom }

/// Immutable category allocation definition within a [BudgetTemplate].
class BudgetTemplateCategory {
  /// Creates a [BudgetTemplateCategory].
  const BudgetTemplateCategory({
    required this.id,
    required this.name,
    required this.group,
    required this.iconName,
    required this.colorHex,
    required this.badgeBackgroundHex,
    required this.iconColorHex,
    required this.percentage,
  }) : assert(
         percentage >= 0 && percentage <= 100,
         'percentage must be between 0 and 100',
       );

  final String id;
  final String name;
  final BudgetCategoryGroup group;
  final String iconName;
  final String colorHex;
  final String badgeBackgroundHex;
  final String iconColorHex;

  /// Target share of the variable budget in whole percent (`0..100`).
  final int percentage;

  /// Converts this template category into a persisted [CategoryItem].
  CategoryItem toCategoryItem({required int sortOrder}) {
    return CategoryItem(
      id: id,
      name: name,
      subtitle: group.label,
      iconName: iconName,
      colorHex: colorHex,
      badgeBackgroundHex: badgeBackgroundHex,
      iconColorHex: iconColorHex,
      type: TransactionType.expense,
      sortOrder: sortOrder,
    );
  }
}

/// Immutable budget template matching Figma `07 - Budget Template Selection`
/// and preview screens `07A`–`07D`.
class BudgetTemplate {
  /// Creates a [BudgetTemplate].
  const BudgetTemplate({
    required this.id,
    required this.name,
    required this.previewTitle,
    required this.description,
    required this.previewDescription,
    required this.focusSummary,
    required this.icon,
    required this.accentColorHex,
    required this.badgeBackgroundHex,
    required this.categories,
    required this.primaryActionLabel,
  });

  final BudgetTemplateId id;
  final String name;
  final String previewTitle;
  final String description;
  final String previewDescription;
  final String focusSummary;
  final IconData icon;
  final String accentColorHex;
  final String badgeBackgroundHex;
  final List<BudgetTemplateCategory> categories;
  final String primaryActionLabel;

  /// Whether this template starts with zero predefined categories (`07D`).
  bool get isCustom => categories.isEmpty;

  /// Computes exact integer minor-unit allocations for each category in
  /// [categories] from [totalBaseMinor], assigning any integer rounding
  /// remainder to the final category so the sum never exceeds [totalBaseMinor].
  Map<String, int> allocateCategoriesMinor(int totalBaseMinor) {
    if (categories.isEmpty || totalBaseMinor <= 0) {
      return <String, int>{
        for (final BudgetTemplateCategory cat in categories) cat.id: 0,
      };
    }

    final Map<String, int> result = <String, int>{};
    int assignedSoFar = 0;
    for (int i = 0; i < categories.length; i++) {
      final BudgetTemplateCategory cat = categories[i];
      final int share = i == categories.length - 1
          ? (totalBaseMinor - assignedSoFar)
          : (totalBaseMinor * cat.percentage) ~/ 100;
      final int safeShare = share < 0 ? 0 : share;
      result[cat.id] = safeShare;
      assignedSoFar += safeShare;
    }
    return result;
  }
}

/// Catalog of Dhare's built-in budget templates matching Figma `07` and
/// previews `07A`, `07B`, `07C`, and `07D`.
abstract final class BudgetTemplates {
  /// Default example preview budget base (`LKR 100,000.00` in minor units)
  /// shown in Figma previews when no monthly income is configured yet.
  static const int defaultPreviewBaseMinor = 10000000;

  /// `07A` — Essential Budget (5 categories).
  static const BudgetTemplate essential = BudgetTemplate(
    id: BudgetTemplateId.essential,
    name: 'Essential Budget',
    previewTitle: 'Essential Budget',
    description: 'Simple plan for everyday expenses.',
    previewDescription: 'Simple plan for everyday expenses.',
    focusSummary: 'Bills, Groceries, Transport & Savings',
    icon: Icons.shopping_cart_rounded,
    accentColorHex: '#F87171',
    badgeBackgroundHex: '#3B181C',
    primaryActionLabel: 'Use This Template',
    categories: <BudgetTemplateCategory>[
      BudgetTemplateCategory(
        id: 'tpl_essential_bills',
        name: 'Bills & Utilities',
        group: BudgetCategoryGroup.bills,
        iconName: 'bolt',
        colorHex: '#38BDF8',
        badgeBackgroundHex: '#0E2A38',
        iconColorHex: '#38BDF8',
        percentage: 30,
      ),
      BudgetTemplateCategory(
        id: 'tpl_essential_groceries',
        name: 'Groceries',
        group: BudgetCategoryGroup.needs,
        iconName: 'shopping_cart',
        colorHex: '#F59E0B',
        badgeBackgroundHex: '#33250B',
        iconColorHex: '#FBBF24',
        percentage: 25,
      ),
      BudgetTemplateCategory(
        id: 'tpl_essential_transport',
        name: 'Transport',
        group: BudgetCategoryGroup.needs,
        iconName: 'directions_transit',
        colorHex: '#22C55E',
        badgeBackgroundHex: '#122E1E',
        iconColorHex: '#4ADE80',
        percentage: 15,
      ),
      BudgetTemplateCategory(
        id: 'tpl_essential_savings',
        name: 'Savings',
        group: BudgetCategoryGroup.savings,
        iconName: 'savings',
        colorHex: '#8DF02B',
        badgeBackgroundHex: '#233312',
        iconColorHex: '#8DF02B',
        percentage: 20,
      ),
      BudgetTemplateCategory(
        id: 'tpl_essential_misc',
        name: 'Miscellaneous',
        group: BudgetCategoryGroup.wants,
        iconName: 'shopping_bag',
        colorHex: '#A78BFA',
        badgeBackgroundHex: '#24183D',
        iconColorHex: '#A78BFA',
        percentage: 10,
      ),
    ],
  );

  /// `07B` — Student Budget (5 categories).
  static const BudgetTemplate student = BudgetTemplate(
    id: BudgetTemplateId.student,
    name: 'Student Budget',
    previewTitle: 'Student Budget Template',
    description: 'Built for student and campus costs.',
    previewDescription: 'Built for study, food, and campus costs.',
    focusSummary: 'Education, Food, Transport & Personal',
    icon: Icons.school_rounded,
    accentColorHex: '#FBBF24',
    badgeBackgroundHex: '#33250B',
    primaryActionLabel: 'Use This Template',
    categories: <BudgetTemplateCategory>[
      BudgetTemplateCategory(
        id: 'tpl_student_education',
        name: 'Education & Courses',
        group: BudgetCategoryGroup.needs,
        iconName: 'school',
        colorHex: '#38BDF8',
        badgeBackgroundHex: '#0E2A38',
        iconColorHex: '#38BDF8',
        percentage: 30,
      ),
      BudgetTemplateCategory(
        id: 'tpl_student_food',
        name: 'Food & Meals',
        group: BudgetCategoryGroup.needs,
        iconName: 'restaurant',
        colorHex: '#F59E0B',
        badgeBackgroundHex: '#33250B',
        iconColorHex: '#FBBF24',
        percentage: 25,
      ),
      BudgetTemplateCategory(
        id: 'tpl_student_transport',
        name: 'Travel & Transport',
        group: BudgetCategoryGroup.needs,
        iconName: 'directions_transit',
        colorHex: '#38BDF8',
        badgeBackgroundHex: '#0E2A38',
        iconColorHex: '#38BDF8',
        percentage: 15,
      ),
      BudgetTemplateCategory(
        id: 'tpl_student_savings',
        name: 'Emergency Savings',
        group: BudgetCategoryGroup.savings,
        iconName: 'savings',
        colorHex: '#8DF02B',
        badgeBackgroundHex: '#233312',
        iconColorHex: '#8DF02B',
        percentage: 20,
      ),
      BudgetTemplateCategory(
        id: 'tpl_student_personal',
        name: 'Personal Expenses',
        group: BudgetCategoryGroup.wants,
        iconName: 'payments',
        colorHex: '#A78BFA',
        badgeBackgroundHex: '#24183D',
        iconColorHex: '#A78BFA',
        percentage: 10,
      ),
    ],
  );

  /// `07C` — Family Budget (6 categories).
  static const BudgetTemplate family = BudgetTemplate(
    id: BudgetTemplateId.family,
    name: 'Family Budget',
    previewTitle: 'Family Budget',
    description: 'Shared plan for household needs.',
    previewDescription: 'Shared plan for household needs.',
    focusSummary: 'Household Bills, Groceries, Family & Savings',
    icon: Icons.groups_rounded,
    accentColorHex: '#8DF02B',
    badgeBackgroundHex: '#233312',
    primaryActionLabel: 'Use This Template',
    categories: <BudgetTemplateCategory>[
      BudgetTemplateCategory(
        id: 'tpl_family_bills',
        name: 'Household Bills',
        group: BudgetCategoryGroup.bills,
        iconName: 'apartment',
        colorHex: '#38BDF8',
        badgeBackgroundHex: '#0E2A38',
        iconColorHex: '#38BDF8',
        percentage: 25,
      ),
      BudgetTemplateCategory(
        id: 'tpl_family_groceries',
        name: 'Groceries & Food',
        group: BudgetCategoryGroup.needs,
        iconName: 'shopping_cart',
        colorHex: '#F59E0B',
        badgeBackgroundHex: '#33250B',
        iconColorHex: '#FBBF24',
        percentage: 25,
      ),
      BudgetTemplateCategory(
        id: 'tpl_family_savings',
        name: 'Family Savings',
        group: BudgetCategoryGroup.savings,
        iconName: 'savings',
        colorHex: '#22C55E',
        badgeBackgroundHex: '#122E1E',
        iconColorHex: '#4ADE80',
        percentage: 20,
      ),
      BudgetTemplateCategory(
        id: 'tpl_family_education',
        name: 'Education & Kids',
        group: BudgetCategoryGroup.needs,
        iconName: 'school',
        colorHex: '#A78BFA',
        badgeBackgroundHex: '#24183D',
        iconColorHex: '#A78BFA',
        percentage: 15,
      ),
      BudgetTemplateCategory(
        id: 'tpl_family_transport',
        name: 'Transport',
        group: BudgetCategoryGroup.needs,
        iconName: 'directions_transit',
        colorHex: '#A78BFA',
        badgeBackgroundHex: '#24183D',
        iconColorHex: '#A78BFA',
        percentage: 10,
      ),
      BudgetTemplateCategory(
        id: 'tpl_family_health',
        name: 'Health & Personal',
        group: BudgetCategoryGroup.needs,
        iconName: 'medical_services',
        colorHex: '#F87171',
        badgeBackgroundHex: '#3B181C',
        iconColorHex: '#F87171',
        percentage: 5,
      ),
    ],
  );

  /// `07D` — Custom Budget (blank canvas, 0 predefined categories).
  static const BudgetTemplate custom = BudgetTemplate(
    id: BudgetTemplateId.custom,
    name: 'Custom Budget',
    previewTitle: 'Custom Budget',
    description: 'Create your own budget from scratch.',
    previewDescription: 'Create your own budget from scratch.',
    focusSummary: '',
    icon: Icons.pie_chart_rounded,
    accentColorHex: '#38BDF8',
    badgeBackgroundHex: '#0E2A38',
    primaryActionLabel: 'Start Custom Budget',
    categories: <BudgetTemplateCategory>[],
  );

  /// All templates displayed on `07 - Budget Template Selection` in Figma order.
  static const List<BudgetTemplate> all = <BudgetTemplate>[
    essential,
    student,
    family,
    custom,
  ];
}
