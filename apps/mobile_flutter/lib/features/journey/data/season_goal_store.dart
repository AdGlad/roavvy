import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores the optional seasonal goal and the "hide seasons" switch (M340,
/// ADR-197). Local only (shared_preferences); never synced.
///
/// There is no history of missed goals: setting or clearing a goal simply
/// replaces what is stored.
class SeasonGoalStore {
  SeasonGoalStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kGoalYearKey = 'season_goal_year_v1';
  static const kGoalTargetKey = 'season_goal_target_v1';
  static const kSeasonsHiddenKey = 'seasons_hidden_v1';
  static const kGoalArcKey = 'season_goal_arc_v1';

  /// The current goal, or null when none is set (or stored data is invalid).
  Future<SeasonGoal?> loadGoal() async {
    final p = await _prefs();
    final year = p.getInt(kGoalYearKey);
    final target = p.getInt(kGoalTargetKey);
    if (year == null || target == null || target < 1) return null;
    return SeasonGoal(year: year, targetNewCountries: target);
  }

  /// Sets (or replaces) the goal.
  Future<void> setGoal(SeasonGoal goal) async {
    final p = await _prefs();
    await p.setInt(kGoalYearKey, goal.year);
    await p.setInt(kGoalTargetKey, goal.targetNewCountries);
  }

  Future<void> clearGoal() async {
    final p = await _prefs();
    await p.remove(kGoalYearKey);
    await p.remove(kGoalTargetKey);
  }

  /// Whether the user has hidden travel seasons (default: shown).
  Future<bool> seasonsHidden() async =>
      (await _prefs()).getBool(kSeasonsHiddenKey) ?? false;

  Future<void> setSeasonsHidden(bool hidden) async =>
      (await _prefs()).setBool(kSeasonsHiddenKey, hidden);

  /// Whether the goal's progress arc shows on the Journey next node
  /// (default: shown).
  Future<bool> showGoalArc() async =>
      (await _prefs()).getBool(kGoalArcKey) ?? true;

  Future<void> setShowGoalArc(bool show) async =>
      (await _prefs()).setBool(kGoalArcKey, show);
}
