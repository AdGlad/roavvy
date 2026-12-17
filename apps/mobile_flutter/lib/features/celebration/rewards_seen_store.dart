import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart';
import '../journey/records_providers.dart';
import '../xp/xp_event.dart';

/// Remembers which personal records (with their value) and surprise badges
/// have already been celebrated (M332, M335).
///
/// **First run seeds everything as seen**, so existing users are not
/// celebrated for their whole back-filled history. After that,
/// [takeNew] returns only records newly set or beaten and badges newly
/// unlocked, and records them as celebrated.
///
/// Local only: opaque record / badge ids and numbers.
class RewardsSeenStore {
  RewardsSeenStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kRecordsKey = 'celebrated_records_v1';
  static const kSurprisesKey = 'celebrated_surprises_v1';
  static const kSeededKey = 'celebrated_rewards_seeded_v1';

  /// The rewards in [records] / [surprises] not yet celebrated, and marks
  /// them celebrated. On first run, marks everything and returns nothing.
  Future<JourneyRewardsDiff> takeNew({
    required Map<String, PersonalRecord> records,
    required Map<String, SurpriseUnlock> surprises,
  }) async {
    final p = await _prefs();
    final seeded = p.getBool(kSeededKey) == true;
    var diff = const JourneyRewardsDiff();
    if (seeded) {
      diff = diffJourneyRewards(
        previousRecords: _decodeRecords(p.getString(kRecordsKey)),
        currentRecords: records,
        previousSurprises: {
          for (final id in p.getStringList(kSurprisesKey) ?? const <String>[])
            id: SurpriseUnlock(
              badgeId: id,
              unlockedAt: DateTime.utc(1970),
              tripIds: const [],
            ),
        },
        currentSurprises: surprises,
      );
    }
    // Store the current holders. A worse value (a deleted trip) is adopted
    // silently, as [diffJourneyRewards] does; XP keys stop a re-added trip
    // from earning twice.
    final stored = _decodeRecords(p.getString(kRecordsKey))..addAll(records);
    await p.setString(kRecordsKey, _encodeRecords(stored));
    final badgeIds =
        {...?p.getStringList(kSurprisesKey), ...surprises.keys}.toList()
          ..sort();
    await p.setStringList(kSurprisesKey, badgeIds);
    await p.setBool(kSeededKey, true);
    return diff;
  }

  static String _encodeRecords(Map<String, PersonalRecord> r) => jsonEncode({
    for (final e in r.values)
      e.id: {'v': e.value, 't': e.setAt.toUtc().toIso8601String()},
  });

  static Map<String, PersonalRecord> _decodeRecords(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in m.entries)
          e.key: PersonalRecord(
            id: e.key,
            value: (e.value as Map<String, dynamic>)['v'] as num,
            setAt: DateTime.parse(
              (e.value as Map<String, dynamic>)['t'] as String,
            ),
          ),
      };
    } catch (_) {
      return {};
    }
  }
}

/// Deterministic XP keys for records and badges: once per record value, once
/// per badge.
String recordXpKey(PersonalRecord r) => 'record:${r.id}:${r.value}';
String surpriseXpKey(String badgeId) => 'surprise:$badgeId';

final rewardsSeenStoreProvider = Provider<RewardsSeenStore>(
  (_) => RewardsSeenStore(),
);

/// Computes the current records and badges, takes the ones not yet
/// celebrated, and awards their XP once each ([XpReason.recordSet] +40,
/// [XpReason.surpriseBadge] +60). Returns the diff for the queue.
class RewardsCollector {
  RewardsCollector(this._ref);

  final Ref _ref;

  Future<JourneyRewardsDiff> collect() async {
    final records = await _ref.read(personalRecordsProvider.future);
    final surprises = await _ref.read(surpriseBadgesProvider.future);
    final diff = await _ref
        .read(rewardsSeenStoreProvider)
        .takeNew(records: records, surprises: surprises);
    final xp = _ref.read(xpNotifierProvider.notifier);
    for (final r in diff.newRecords) {
      await xp.awardOnce(
        key: recordXpKey(r),
        reason: XpReason.recordSet,
        source: 'celebration:record',
      );
    }
    for (final s in diff.newSurprises) {
      await xp.awardOnce(
        key: surpriseXpKey(s.badgeId),
        reason: XpReason.surpriseBadge,
        source: 'celebration:surprise',
      );
    }
    return diff;
  }
}

final rewardsCollectorProvider = Provider<RewardsCollector>(
  RewardsCollector.new,
);
