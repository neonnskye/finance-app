import 'dart:math' as math;

import '../data/models/category_model.dart';
import '../data/models/expense_entry.dart';
import '../data/models/goal_model.dart';
import 'period.dart';
import 'summary_calculator.dart';

/// Monthly contribution total for one savings goal, in integer cents.
class GoalMonthlyContribution {
  /// Creates an immutable [GoalMonthlyContribution].
  const GoalMonthlyContribution({
    required this.monthKey,
    required this.label,
    required this.amount,
  });

  /// Canonical month key (`'YYYY-MM'`) in Asia/Colombo time.
  final String monthKey;

  /// Short month label (for example, `'Oct'`).
  final String label;

  /// Contributed amount in integer cents.
  final int amount;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is GoalMonthlyContribution &&
            other.monthKey == monthKey &&
            other.label == label &&
            other.amount == amount);
  }

  @override
  int get hashCode => Object.hash(monthKey, label, amount);
}

/// Progress summary for a single savings goal. All monetary amounts are
/// integer cents.
class GoalProgress {
  /// Creates an immutable [GoalProgress].
  const GoalProgress({
    required this.goal,
    required this.totalContributed,
    required this.remainingAmount,
    required this.progressRatio,
    required this.monthlyContributions,
  });

  /// Underlying savings goal.
  final GoalModel goal;

  /// Total contributed across all `goal_savings` entries for this goal (cents).
  final int totalContributed;

  /// Remaining cents needed to reach [GoalModel.targetAmount] (`>= 0`).
  final int remainingAmount;

  /// Progress fraction clamped to `0.0..1.0` (`0.0` when `targetAmount <= 0`).
  final double progressRatio;

  /// Chronological monthly contributions for this goal.
  final List<GoalMonthlyContribution> monthlyContributions;
}

/// Pure-Dart calculator for savings goal progress based on expense rows in the
/// `goal_savings` category that carry a non-null `goalId`.
class GoalSavingsCalculator {
  /// Creates a [GoalSavingsCalculator].
  const GoalSavingsCalculator();

  /// Computes [GoalProgress] for every goal in [goals].
  List<GoalProgress> calculate({
    required List<GoalModel> goals,
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
  }) {
    final Set<String> goalSavingsIds = SummaryCalculator.goalSavingsIdsFrom(
      categories,
    );

    final Map<String, Map<String, int>> monthlyByGoal = {};
    final Map<String, int> totalsByGoal = {};
    final String? defaultSingleGoalId = goals.length == 1
        ? goals.single.id
        : null;

    for (final ExpenseEntry entry in expenses) {
      if (!goalSavingsIds.contains(entry.categoryId)) {
        continue;
      }
      final String? goalId = entry.goalId ?? defaultSingleGoalId;
      if (goalId == null) {
        continue;
      }
      totalsByGoal[goalId] = (totalsByGoal[goalId] ?? 0) + entry.amount;
      final String monthKey = PeriodHelper.keyForUtc(
        entry.spentAt,
        PeriodType.month,
      );
      final Map<String, int> goalMonths = monthlyByGoal.putIfAbsent(
        goalId,
        () => <String, int>{},
      );
      goalMonths[monthKey] = (goalMonths[monthKey] ?? 0) + entry.amount;
    }

    return goals
        .map((GoalModel goal) {
          final int contributed = totalsByGoal[goal.id] ?? 0;
          final int remaining = math.max(0, goal.targetAmount - contributed);
          final double ratio = goal.targetAmount <= 0
              ? 0.0
              : (contributed / goal.targetAmount).clamp(0.0, 1.0);

          final Map<String, int> rawMonths =
              monthlyByGoal[goal.id] ?? const <String, int>{};
          final List<String> sortedKeys = rawMonths.keys.toList()..sort();
          final List<GoalMonthlyContribution> contributions = sortedKeys
              .map(
                (String key) => GoalMonthlyContribution(
                  monthKey: key,
                  label: PeriodHelper.labelForKey(key, PeriodType.month),
                  amount: rawMonths[key]!,
                ),
              )
              .toList(growable: false);

          return GoalProgress(
            goal: goal,
            totalContributed: contributed,
            remainingAmount: remaining,
            progressRatio: ratio,
            monthlyContributions: contributions,
          );
        })
        .toList(growable: false);
  }
}
