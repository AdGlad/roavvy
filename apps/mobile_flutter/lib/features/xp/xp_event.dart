import 'package:shared_models/shared_models.dart';

/// Reason an XP award was made.
///
/// Stored by name in the `xp_events` table, so values may be added but never
/// renamed or removed.
enum XpReason {
  newCountry,
  regionCompleted,
  scanCompleted,
  share,

  /// M335 personal records (+40), once per record value: by the scan's
  /// celebration and, outside a scan, by the Badges sync (M363).
  recordSet,

  /// Surprise badges (+60), once per badge; awarded like [recordSet].
  surpriseBadge,

  /// M336 side quests — reserved by M330, not yet awarded (daily cap 30).
  sideQuest,

  /// Sharing a Year in Travel recap (M350, ADR-198 rule 7): +30, capped at
  /// once per recap year by [XpAwardKeys.recapShared].
  recapShared,
}

// ── Award table (M330 "Fair XP", ADR-197) ─────────────────────────────────────

/// XP awarded per [XpReason]. Level thresholds ([kXpThresholds]) are
/// unaffected by this table.
const Map<XpReason, int> kXpAwardAmounts = {
  XpReason.newCountry: 50,
  XpReason.regionCompleted: 100,
  XpReason.scanCompleted: 25,
  XpReason.share: 30,
  XpReason.recordSet: 40,
  XpReason.surpriseBadge: 60,
  XpReason.sideQuest: 10,
  XpReason.recapShared: 30,
};

/// Per-calendar-day XP caps. Reasons not listed are uncapped per day.
/// Enforced by `XpNotifier.awardCapped` (M336).
const Map<XpReason, int> kXpDailyCaps = {XpReason.sideQuest: 30};

/// XP for [reason] from [kXpAwardAmounts].
int xpAmountFor(XpReason reason) => kXpAwardAmounts[reason] ?? 0;

/// Scan XP: +25 only when the scan found at least one new trip or new
/// country; otherwise 0, which ends re-scan farming (M330).
int scanXpFor({required int newTripCount, required int newCountryCount}) =>
    (newTripCount > 0 || newCountryCount > 0)
        ? xpAmountFor(XpReason.scanCompleted)
        : 0;

/// Deterministic award keys. Each key is used as the XP event id, so the
/// `xp_events` primary key itself records "already awarded" (M330).
abstract final class XpAwardKeys {
  static String _day(DateTime when) {
    final d = when.toLocal();
    final m = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$dd';
  }

  /// Sharing one trip from the Journey trip sheet: once per trip id.
  static String shareTrip(String tripId) => 'share:trip:$tripId';

  /// Sharing the Journey card: once per calendar day.
  static String shareJourney(DateTime when) => 'share:journey:${_day(when)}';

  /// Sharing from the Map: once per calendar day.
  static String shareMap(DateTime when) => 'share:map:${_day(when)}';

  /// Sharing the Year in Travel recap for [year]: once per year (M350).
  /// Awarding a key that exists is a no-op, so sharing twice (or replaying
  /// an offline share) awards once.
  static String recapShared(int year) => 'recap:shared:$year';

  /// The recap year of a [recapShared] key, or null for any other key.
  static int? yearOfRecapShared(String key) =>
      key.startsWith('recap:shared:')
          ? int.tryParse(key.substring('recap:shared:'.length))
          : null;

  /// Slot [slot] of [reason]'s daily cap on [when]'s local day (M336).
  static String dailySlot(XpReason reason, DateTime when, int slot) =>
      'cap:${reason.name}:${_day(when)}:$slot';

  /// A country added by hand (M364): new-country XP once per country code,
  /// however often it is removed and added again.
  static String newCountry(String countryCode) =>
      'country:${countryCode.toUpperCase()}';

  /// Region achievement bonus: once per achievement id.
  static String regionCompleted(String achievementId) =>
      'region:$achievementId';
}

/// An individual XP award event.
class XpEvent {
  const XpEvent({
    required this.id,
    required this.reason,
    required this.amount,
    required this.awardedAt,
  });

  /// UUID v4 identifier.
  final String id;

  final XpReason reason;

  /// XP points awarded.
  final int amount;

  /// UTC timestamp of the award.
  final DateTime awardedAt;
}

/// The user's current XP state, derived by [XpNotifier].
class XpState {
  const XpState({
    required this.totalXp,
    required this.level,
    required this.levelLabel,
    required this.progressFraction,
    required this.xpToNextLevel,
  });

  final int totalXp;

  /// 1-indexed level (1–8).
  final int level;

  /// Human-readable level name.
  final String levelLabel;

  /// Progress within the current level as a fraction [0.0, 1.0].
  final double progressFraction;

  /// XP needed to reach the next level; 0 at max level.
  final int xpToNextLevel;

  static const zero = XpState(
    totalXp: 0,
    level: 1,
    levelLabel: 'Traveller',
    progressFraction: 0.0,
    xpToNextLevel: 100,
  );
}

// ── Level thresholds ──────────────────────────────────────────────────────────
//
// M362: the ladder itself lives in `LevelTable` (packages/shared_models), the
// one source for names, emoji, thresholds and colours. These lists are views
// of it, kept for existing callers.

/// XP required to reach each level (index = level - 1).
final List<int> kXpThresholds = List.unmodifiable(LevelTable.thresholds);

/// Label for each level (index = level - 1), from [LevelTable].
final List<String> kLevelLabels = List.unmodifiable(LevelTable.names);

/// Emoji for each level (index = level - 1), from [LevelTable].
final List<String> kLevelEmojis = List.unmodifiable(LevelTable.emojis);

/// Emoji for [levelLabel] from [LevelTable]; '✈️' for an unknown label.
String levelEmojiForLabel(String levelLabel) =>
    LevelTable.byName(levelLabel)?.emoji ?? '✈️';

/// Computes [XpState] from a total XP value.
XpState xpStateFromTotal(int totalXp) {
  final def = LevelTable.forXp(totalXp);
  final next = LevelTable.next(def.level);

  final progressFraction =
      next == null
          ? 1.0
          : (totalXp - def.xpRequired) / (next.xpRequired - def.xpRequired);
  final xpToNextLevel = next == null ? 0 : next.xpRequired - totalXp;

  return XpState(
    totalXp: totalXp,
    level: def.level,
    levelLabel: def.name,
    progressFraction: progressFraction.clamp(0.0, 1.0),
    xpToNextLevel: xpToNextLevel < 0 ? 0 : xpToNextLevel,
  );
}
