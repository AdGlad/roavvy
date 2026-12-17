import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which trip and achievement ids have already been shown on
/// Journey (M325, ADR-197), so later milestones can style "new" finds and
/// play the reveal.
///
/// Local only (shared_preferences); ids are opaque trip / achievement ids and
/// never leave the device.
///
/// **First run seeds everything as seen.** The first time the store is read
/// after the update, every id passed in is recorded as seen, so existing
/// users do not see their whole history flagged "new".
class JourneySeenStore {
  JourneySeenStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kSeenIdsKey = 'journey_seen_ids_v1';
  static const kSeededKey = 'journey_seen_seeded_v1';

  /// The ids already seen. On first run, seeds [currentIds] as seen and
  /// returns them.
  Future<Set<String>> loadSeen({required Set<String> currentIds}) async {
    final p = await _prefs();
    if (p.getBool(kSeededKey) != true) {
      await p.setStringList(kSeenIdsKey, currentIds.toList()..sort());
      await p.setBool(kSeededKey, true);
      return {...currentIds};
    }
    return (p.getStringList(kSeenIdsKey) ?? const <String>[]).toSet();
  }

  /// The subset of [currentIds] not seen since the last [markViewed].
  Future<Set<String>> newSinceLastView(Set<String> currentIds) async {
    final seen = await loadSeen(currentIds: currentIds);
    return currentIds.difference(seen);
  }

  /// Records [ids] as seen (added to what is already stored).
  Future<void> markViewed(Iterable<String> ids) async {
    final p = await _prefs();
    final seen =
        (p.getStringList(kSeenIdsKey) ?? const <String>[]).toSet()..addAll(ids);
    await p.setStringList(kSeenIdsKey, seen.toList()..sort());
    await p.setBool(kSeededKey, true);
  }
}
