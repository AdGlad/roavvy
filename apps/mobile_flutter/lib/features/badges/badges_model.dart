import 'package:shared_models/shared_models.dart';

import '../celebration/scan_celebration_events.dart' show recordTitle;
import '../journey/model/journey_model.dart';
import '../journey/widgets/journey_record_node.dart' show recordValueLabel;

/// What a badge on the Badges screen (M363, ADR-199) is.
enum BadgeKind { achievement, record, surprise }

/// One badge on the Badges screen: an achievement (earned or locked), a
/// current personal record, or an earned surprise badge.
class BadgeEntry {
  const BadgeEntry({
    required this.id,
    required this.kind,
    required this.title,
    required this.description,
    this.achievement,
    this.record,
    this.earnedAt,
    this.tripIds = const [],
    this.current = 0,
    this.target = 1,
  });

  /// Achievement id, [PersonalRecordIds] id or surprise badge id. The three
  /// id spaces do not overlap (`record_…`, `surprise_…`).
  final String id;
  final BadgeKind kind;
  final String title;

  /// For an achievement or surprise: what it asks for ("Visit 10
  /// countries"). For a record: its value ("21 nights").
  final String description;

  final Achievement? achievement;
  final PersonalRecord? record;

  /// Null while locked.
  final DateTime? earnedAt;

  /// Trips that earned it (records and surprises carry them; achievements
  /// are anchored through the Journey path, see [anchorTripIdFor]).
  final List<String> tripIds;

  /// Progress for a locked achievement.
  final int current;
  final int target;

  bool get earned => earnedAt != null;

  double get fraction =>
      target <= 0 ? 1.0 : (current / target).clamp(0.0, 1.0).toDouble();

  int get remaining => current >= target ? 0 : target - current;

  /// The key the new-badge dot is tracked by. A record beaten again is new
  /// again, so its value is part of the key.
  String get seenKey => switch (kind) {
    BadgeKind.record => '$id@${record?.value}',
    _ => id,
  };
}

/// Everything the Badges screen shows, built from local data only.
class BadgesModel {
  const BadgesModel({
    this.shelf = const [],
    this.records = const [],
    this.surprises = const [],
    this.locked = const [],
    this.hiddenSurprisesLeft = 0,
  });

  static const empty = BadgesModel();

  /// Earned achievements, newest first.
  final List<BadgeEntry> shelf;

  /// Current personal records, in [PersonalRecordIds.all] order.
  final List<BadgeEntry> records;

  /// Earned surprise badges, newest first.
  final List<BadgeEntry> surprises;

  /// Locked achievements, by category then target.
  final List<BadgeEntry> locked;

  /// Surprise badges not yet found (shown as a count only: they stay hidden
  /// until earned).
  final int hiddenSurprisesLeft;

  /// Every earned badge (shelf, records, surprises).
  List<BadgeEntry> get earned => [...shelf, ...records, ...surprises];

  int get earnedCount => shelf.length + records.length + surprises.length;

  /// The most recently earned badge of any kind.
  BadgeEntry? get newest {
    BadgeEntry? best;
    for (final b in earned) {
      if (best == null || b.earnedAt!.isAfter(best.earnedAt!)) best = b;
    }
    return best;
  }

  Set<String> get earnedSeenKeys => {for (final b in earned) b.seenKey};

  /// Up to [n] locked achievements closest to done ("Next up").
  List<BadgeEntry> nextUp([int n = 3]) {
    final started =
        locked.where((b) => b.current > 0 && b.remaining > 0).toList()
          ..sort((a, b) {
            final c = b.fraction.compareTo(a.fraction);
            return c != 0 ? c : a.remaining.compareTo(b.remaining);
          });
    return started.take(n).toList();
  }

  /// Locked achievements grouped by category, in enum order.
  Map<AchievementCategory, List<BadgeEntry>> get lockedByCategory {
    final out = <AchievementCategory, List<BadgeEntry>>{};
    for (final c in AchievementCategory.values) {
      final list = locked.where((b) => b.achievement?.category == c).toList();
      if (list.isNotEmpty) out[c] = list;
    }
    return out;
  }

  BadgeEntry? byId(String id) {
    for (final b in [...earned, ...locked]) {
      if (b.id == id) return b;
    }
    return null;
  }

  /// The next achievement up in [b]'s series (same [badgeSeries], higher
  /// target), earned or not. Null for records, surprises and series tops.
  BadgeEntry? nextInSeries(BadgeEntry b) {
    final a = b.achievement;
    if (b.kind != BadgeKind.achievement || a == null) return null;
    final series = badgeSeries(a.id);
    Achievement? next;
    for (final c in kAchievements) {
      if (badgeSeries(c.id) != series) continue;
      if (c.progressTarget <= a.progressTarget) continue;
      if (next == null || c.progressTarget < next.progressTarget) next = c;
    }
    return next == null ? null : byId(next.id);
  }

  /// Builds the model. [unlockedAt] maps earned achievement ids to their
  /// unlock dates; [progress] measures the locked ones.
  static BadgesModel build({
    required Map<String, DateTime> unlockedAt,
    required AchievementProgress progress,
    Map<String, PersonalRecord> records = const {},
    Map<String, SurpriseUnlock> surprises = const {},
    List<Achievement> achievements = kAchievements,
  }) {
    final shelf = <BadgeEntry>[];
    final locked = <BadgeEntry>[];
    for (final a in achievements) {
      final at = unlockedAt[a.id];
      final entry = BadgeEntry(
        id: a.id,
        kind: BadgeKind.achievement,
        title: a.title,
        description: a.description,
        achievement: a,
        earnedAt: at,
        current: at != null ? a.progressTarget : progress.current(a),
        target: a.progressTarget,
      );
      (at != null ? shelf : locked).add(entry);
    }
    shelf.sort((x, y) => y.earnedAt!.compareTo(x.earnedAt!));
    locked.sort((x, y) {
      final c = x.achievement!.category.index.compareTo(
        y.achievement!.category.index,
      );
      return c != 0 ? c : x.target.compareTo(y.target);
    });

    final recordEntries = [
      for (final id in PersonalRecordIds.all)
        if (records[id] != null) _recordEntry(records[id]!),
      for (final r in records.values)
        if (!PersonalRecordIds.all.contains(r.id)) _recordEntry(r),
    ];

    final surpriseEntries = <BadgeEntry>[];
    for (final e in surprises.entries) {
      final def = surpriseBadgeFor(e.key);
      surpriseEntries.add(
        BadgeEntry(
          id: e.key,
          kind: BadgeKind.surprise,
          title: def?.title ?? 'Surprise badge',
          description: def?.description ?? 'A hidden badge.',
          achievement: def,
          earnedAt: e.value.unlockedAt,
          tripIds: e.value.tripIds,
          current: 1,
          target: 1,
        ),
      );
    }
    surpriseEntries.sort((x, y) => y.earnedAt!.compareTo(x.earnedAt!));
    final hiddenLeft =
        kSurpriseBadges.where((b) => !surprises.containsKey(b.id)).length;

    return BadgesModel(
      shelf: shelf,
      records: recordEntries,
      surprises: surpriseEntries,
      locked: locked,
      hiddenSurprisesLeft: hiddenLeft,
    );
  }

  static BadgeEntry _recordEntry(PersonalRecord r) => BadgeEntry(
    id: r.id,
    kind: BadgeKind.record,
    title: recordTitle(r.id),
    description: recordValueLabel(r),
    record: r,
    earnedAt: r.setAt,
    tripIds: r.tripIds,
  );
}

/// The surprise badge definition for [id] ([kSurpriseBadges], a
/// "{year} in Travel" badge or a monthly quest badge), or null when unknown.
Achievement? surpriseBadgeFor(String id) {
  for (final b in kSurpriseBadges) {
    if (b.id == id) return b;
  }
  final quest = SurpriseBadgeIds.monthOfQuestMonth(id);
  if (quest != null) return questMonthBadge(quest.year, quest.month);
  final region = heritageRegionBadgeFor(id); // M375
  if (region != null) return region;
  final year = SurpriseBadgeIds.yearOfYearInTravel(id);
  return year == null ? null : yearInTravelBadge(year);
}

/// The series an achievement id belongs to: the id without its trailing
/// tier (`countries_10` → `countries`, `continent_europe_3` →
/// `continent_europe`, `continents_all` → `continents`).
String badgeSeries(String id) {
  final i = id.lastIndexOf('_');
  if (i <= 0) return id;
  final tail = id.substring(i + 1);
  if (int.tryParse(tail) != null || tail == 'all') return id.substring(0, i);
  return id;
}

/// "How to earn" for a locked achievement.
String howToEarn(BadgeEntry b) {
  final base =
      b.description.endsWith('.') ? b.description : '${b.description}.';
  if (b.kind != BadgeKind.achievement || b.earned) return base;
  return '$base ${b.current} of ${b.target} so far.';
}

/// The trip an achievement was earned on, from the Journey path: the trip
/// (or the newest trip of the unit) just below its milestone node. Null when
/// the path does not place it.
String? anchorTripIdFor(List<JourneyItem> items, String achievementId) {
  for (var i = 0; i < items.length; i++) {
    final it = items[i];
    final hit = switch (it) {
      JourneyMilestone(:final achievement) => achievement.id == achievementId,
      JourneyCluster(:final milestones) => milestones.any(
        (m) => m.achievement.id == achievementId,
      ),
      _ => false,
    };
    if (!hit) continue;
    for (var j = i + 1; j < items.length; j++) {
      final t = items[j];
      if (t is JourneyTrip) return t.trip.id;
      if (t is JourneyTripUnit && t.trips.isNotEmpty) {
        return t.trips.last.trip.id;
      }
    }
    return null;
  }
  return null;
}
