import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

// M356: when the "Save your map" card appears on a scan result.
//
// - Only for an anonymous user with at least one country.
// - At most [SaveYourMapPromptRules.maxShows] times, ever.
// - Once shown (and dismissed or ignored) it comes back only after the map
//   gains a new country, so it never nags on an unchanged map.

/// What has been shown so far. Persisted locally (never synced).
@immutable
class SaveYourMapPromptState {
  const SaveYourMapPromptState({this.timesShown = 0, this.lastShownAtCount});

  /// How many times the card has appeared on a result.
  final int timesShown;

  /// The visited-country count when it last appeared, or null if never.
  final int? lastShownAtCount;

  @override
  bool operator ==(Object other) =>
      other is SaveYourMapPromptState &&
      other.timesShown == timesShown &&
      other.lastShownAtCount == lastShownAtCount;

  @override
  int get hashCode => Object.hash(timesShown, lastShownAtCount);
}

/// Pure frequency rules for the result card.
abstract final class SaveYourMapPromptRules {
  static const maxShows = 3;

  /// Whether the card should appear on a result with [countryCount] visited
  /// countries.
  static bool shouldShow(
    SaveYourMapPromptState state, {
    required int countryCount,
    required bool isAnonymous,
  }) {
    if (!isAnonymous || countryCount <= 0) return false;
    if (state.timesShown >= maxShows) return false;
    final last = state.lastShownAtCount;
    return last == null || countryCount > last;
  }

  /// The state after the card appeared at [countryCount].
  static SaveYourMapPromptState recordShown(
    SaveYourMapPromptState state,
    int countryCount,
  ) => SaveYourMapPromptState(
    timesShown: state.timesShown + 1,
    lastShownAtCount: countryCount,
  );
}

/// Reads and writes [SaveYourMapPromptState] in SharedPreferences.
class SaveYourMapPromptStore {
  const SaveYourMapPromptStore();

  static const _kShows = 'save_map_prompt_shows';
  static const _kLastCount = 'save_map_prompt_last_count';

  Future<SaveYourMapPromptState> load() async {
    final prefs = await SharedPreferences.getInstance();
    return SaveYourMapPromptState(
      timesShown: prefs.getInt(_kShows) ?? 0,
      lastShownAtCount: prefs.getInt(_kLastCount),
    );
  }

  Future<void> save(SaveYourMapPromptState state) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kShows, state.timesShown);
    final last = state.lastShownAtCount;
    if (last == null) {
      await prefs.remove(_kLastCount);
    } else {
      await prefs.setInt(_kLastCount, last);
    }
  }

  /// Applies the rules for a result at [countryCount] and, when the card
  /// should show, records the showing. Returns whether to show it.
  Future<bool> claimShowing({
    required int countryCount,
    required bool isAnonymous,
  }) async {
    final state = await load();
    if (!SaveYourMapPromptRules.shouldShow(
      state,
      countryCount: countryCount,
      isAnonymous: isAnonymous,
    )) {
      return false;
    }
    await save(SaveYourMapPromptRules.recordShown(state, countryCount));
    return true;
  }
}
