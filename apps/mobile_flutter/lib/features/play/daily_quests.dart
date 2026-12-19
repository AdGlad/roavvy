// Daily quests (M360, ADR-199; flag ux_v3_habit).
//
// Features emit local [QuestEvent]s through [recordQuestEvent]. The
// [QuestTracker] stores today's events, completes the day's quests (chosen
// once a day by the pure [QuestEngine]), plays the light beat, and when all
// quests are done awards the side-quest XP (inside the shared 30/day cap)
// and, on the 10th quest day of a month, that month's badge. Everything is
// local (SharedPreferences); nothing here syncs.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers.dart'
    show effectiveVisitsProvider, tripListProvider, xpNotifierProvider;
import '../../core/ux_v3_flags.dart';
import '../celebration/celebration_mode.dart';
import '../challenge/daily_challenge_service.dart' show todayLocal;
import '../xp/xp_event.dart';
import '../xp/xp_notifier.dart';

export 'package:shared_models/shared_models.dart'
    show QuestEvent, QuestKind, QuestEligibility, QuestEngine;

// ── Emit ──────────────────────────────────────────────────────────────────────

/// `ref.read`, `WidgetRef.read` or `ProviderContainer.read`.
typedef QuestReader = T Function<T>(ProviderListenable<T> provider);

/// Records a local quest event (M360). A no-op with `ux_v3_habit` off.
/// Fire and forget: never throws, never blocks the caller.
void recordQuestEvent(QuestReader read, QuestEvent event) {
  try {
    if (!read(uxV3FlagsProvider).habit) return;
    unawaited(read(questTrackerProvider).record(event));
  } catch (_) {
    // No container / store (tests, dev entrypoints): quests are decoration.
  }
}

// ── Store ─────────────────────────────────────────────────────────────────────

/// Today's quests and their reward state.
class QuestDayState {
  const QuestDayState({
    required this.date,
    required this.quests,
    this.rewarded = false,
    this.rewardXp = 0,
    this.momentShown = false,
    this.badgeMonth,
  });

  final String date;
  final List<QuestKind> quests;

  /// All quests done and the reward claimed (once per day).
  final bool rewarded;

  /// XP the all-done reward earned (0 when the daily cap was already full).
  final int rewardXp;

  /// The all-done moment was shown on the hub.
  final bool momentShown;

  /// `YYYY-MM` when this day earned the monthly badge.
  final String? badgeMonth;

  QuestDayState copyWith({
    bool? rewarded,
    int? rewardXp,
    bool? momentShown,
    String? badgeMonth,
  }) => QuestDayState(
    date: date,
    quests: quests,
    rewarded: rewarded ?? this.rewarded,
    rewardXp: rewardXp ?? this.rewardXp,
    momentShown: momentShown ?? this.momentShown,
    badgeMonth: badgeMonth ?? this.badgeMonth,
  );

  Map<String, Object?> toJson() => {
    'date': date,
    'quests': [for (final q in quests) q.name],
    'rewarded': rewarded,
    'rewardXp': rewardXp,
    'momentShown': momentShown,
    if (badgeMonth != null) 'badgeMonth': badgeMonth,
  };

  static QuestDayState? fromJson(Object? json) {
    if (json is! Map) return null;
    final date = json['date'];
    final quests = json['quests'];
    if (date is! String || quests is! List) return null;
    return QuestDayState(
      date: date,
      quests: [
        for (final n in quests)
          if (n is String && QuestKind.byName(n) != null) QuestKind.byName(n)!,
      ],
      rewarded: json['rewarded'] == true,
      rewardXp: json['rewardXp'] is int ? json['rewardXp'] as int : 0,
      momentShown: json['momentShown'] == true,
      badgeMonth:
          json['badgeMonth'] is String ? json['badgeMonth'] as String : null,
    );
  }
}

/// Local quest storage: today's events and quests, quest days, and the
/// monthly badges awarded.
class QuestStore {
  QuestStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kEventsKey = 'quest_events_v1';
  static const kDayKey = 'quest_day_v1';
  static const kQuestDaysKey = 'quest_days_v1';
  static const kMonthBadgesKey = 'quest_month_badges_v1';

  static const _keepEventDays = 3;
  static const _keepQuestDays = 62;

  Future<Map<String, List<String>>> _allEvents(SharedPreferences p) async {
    try {
      final raw = jsonDecode(p.getString(kEventsKey) ?? '{}');
      if (raw is! Map) return {};
      return {
        for (final e in raw.entries)
          if (e.value is List)
            e.key as String: [for (final v in e.value as List) '$v'],
      };
    } catch (_) {
      return {};
    }
  }

  /// Events seen on [date].
  Future<Set<QuestEvent>> events(String date) async {
    final names = (await _allEvents(await _prefs()))[date] ?? const [];
    return {
      for (final e in QuestEvent.values)
        if (names.contains(e.name)) e,
    };
  }

  /// Adds [event] to [date]'s events.
  Future<void> addEvent(String date, QuestEvent event) async {
    final p = await _prefs();
    final all = await _allEvents(p);
    final day = all.putIfAbsent(date, () => []);
    if (day.contains(event.name)) return;
    day.add(event.name);
    final keys = all.keys.toList()..sort();
    for (final k in keys.take(
      keys.length > _keepEventDays ? keys.length - _keepEventDays : 0,
    )) {
      all.remove(k);
    }
    await p.setString(kEventsKey, jsonEncode(all));
  }

  /// The stored quests for [date], or null when not chosen yet today.
  Future<QuestDayState?> loadDay(String date) async {
    try {
      final raw = (await _prefs()).getString(kDayKey);
      if (raw == null) return null;
      final day = QuestDayState.fromJson(jsonDecode(raw));
      return day?.date == date ? day : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDay(QuestDayState day) async =>
      (await _prefs()).setString(kDayKey, jsonEncode(day.toJson()));

  /// Days (`YYYY-MM-DD`) on which every quest was done.
  Future<List<String>> questDays() async =>
      (await _prefs()).getStringList(kQuestDaysKey) ?? const [];

  Future<void> addQuestDay(String date) async {
    final p = await _prefs();
    final days = p.getStringList(kQuestDaysKey) ?? const <String>[];
    if (days.contains(date)) return;
    final next = [...days, date];
    await p.setStringList(
      kQuestDaysKey,
      next.length > _keepQuestDays
          ? next.sublist(next.length - _keepQuestDays)
          : next,
    );
  }

  /// `YYYY-MM` → when that month's quest badge was earned.
  Future<Map<String, DateTime>> monthBadges() async {
    try {
      final raw = jsonDecode(
        (await _prefs()).getString(kMonthBadgesKey) ?? '{}',
      );
      if (raw is! Map) return {};
      final out = <String, DateTime>{};
      for (final e in raw.entries) {
        final at = DateTime.tryParse('${e.value}');
        if (at != null) out['${e.key}'] = at;
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  /// Records [month]'s badge; returns false when it was already awarded.
  Future<bool> awardMonthBadge(String month, DateTime at) async {
    final all = await monthBadges();
    if (all.containsKey(month)) return false;
    all[month] = at;
    await (await _prefs()).setString(
      kMonthBadgesKey,
      jsonEncode({
        for (final e in all.entries) e.key: e.value.toIso8601String(),
      }),
    );
    return true;
  }
}

final questStoreProvider = Provider<QuestStore>((_) => QuestStore());

/// Clock for quests (local wall-clock time); overridable in tests.
final questClockProvider = Provider<DateTime Function()>((_) => DateTime.now);

// ── Feedback ──────────────────────────────────────────────────────────────────

/// Quest haptics (plan: quest done = light beat), honouring Celebrations.
class QuestFeedback {
  const QuestFeedback(this.mode);

  final CelebrationMode mode;

  void questDone() {
    if (mode.haptics) HapticFeedback.lightImpact();
  }

  void allDone() {
    if (mode.haptics) HapticFeedback.mediumImpact();
  }
}

final questFeedbackProvider = Provider<QuestFeedback>(
  (ref) => QuestFeedback(ref.watch(celebrationModeProvider)),
);

// ── Tracker ───────────────────────────────────────────────────────────────────

/// Today's quests as the hub shows them.
class DailyQuestsView {
  const DailyQuestsView({
    required this.day,
    required this.done,
    required this.monthQuestDays,
    required this.monthBadgeEarned,
    required this.year,
    required this.month,
    this.memoryTrip,
    this.undatedCountry,
    this.pageCountry,
  });

  final QuestDayState day;
  final Set<QuestKind> done;

  /// Quest days so far this month, and whether its badge is earned.
  final int monthQuestDays;
  final bool monthBadgeEarned;
  final int year;
  final int month;

  /// Where the travel quests lead today.
  final TripRecord? memoryTrip;
  final String? undatedCountry;
  final String? pageCountry;

  List<QuestKind> get quests => day.quests;
  bool get allDone => quests.isNotEmpty && done.length == quests.length;

  /// Show the all-done moment (once, on the hub).
  bool get showMoment => day.rewarded && !day.momentShown;
}

/// Completes quests from events and hands out the rewards (M360).
class QuestTracker {
  QuestTracker(this._ref);

  final Ref _ref;

  /// Serialises writes so two events at once cannot claim a reward twice.
  Future<void> _queue = Future.value();

  QuestStore get _store => _ref.read(questStoreProvider);

  /// Invalidates [provider] only while something is using it.
  void _refresh(ProviderOrFamily provider) {
    if (provider is ProviderBase && !_ref.exists(provider)) return;
    _ref.invalidate(provider);
  }

  DateTime _now() => _ref.read(questClockProvider)();

  Future<T> _serial<T>(Future<T> Function() task) {
    final c = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        c.complete(await task());
      } catch (e, s) {
        c.completeError(e, s);
      }
    });
    return c.future;
  }

  /// Records [event] for today. Plays the light beat when it completes one
  /// of today's quests, and claims the all-done reward. Never throws.
  Future<void> record(QuestEvent event) async {
    try {
      await _serial(() async {
        final today = todayLocal(_now());
        final before = await _store.events(today);
        await _store.addEvent(today, event);
        final day = await _store.loadDay(today);
        if (day == null) return; // Not chosen yet; counts once the hub opens.
        if (!before.contains(event) &&
            day.quests.any((q) => q.event == event)) {
          _ref.read(questFeedbackProvider).questDone();
        }
        await _settle(day, {...before, event});
      });
      _refresh(dailyQuestsProvider);
    } catch (_) {
      // Quests are decoration: never break the feature that emitted.
    }
  }

  /// Today's quests for [eligibility] (chosen once a day, then fixed), with
  /// any pending reward claimed.
  Future<DailyQuestsView> load(
    QuestEligibility eligibility, {
    List<TripRecord> photoTrips = const [],
    List<String> undatedCountries = const [],
    List<String> visitedCountries = const [],
  }) => _serial(() async {
    final now = _now();
    final today = todayLocal(now);
    var day = await _store.loadDay(today);
    if (day == null) {
      day = QuestDayState(
        date: today,
        quests: QuestEngine.select(date: today, eligibility: eligibility),
      );
      await _store.saveDay(day);
    }
    final events = await _store.events(today);
    day = await _settle(day, events);
    final month = QuestEngine.monthKey(now.year, now.month);
    final badges = await _store.monthBadges();
    // A day-stable pick for where each travel quest leads.
    final seed = now.year * 400 + now.month * 31 + now.day;
    T? pick<T>(List<T> xs) => xs.isEmpty ? null : xs[seed % xs.length];
    return DailyQuestsView(
      day: day,
      done: QuestEngine.completed(day.quests, events),
      monthQuestDays: QuestEngine.questDaysInMonth(
        await _store.questDays(),
        now.year,
        now.month,
      ),
      monthBadgeEarned: badges.containsKey(month),
      year: now.year,
      month: now.month,
      memoryTrip: pick(photoTrips),
      undatedCountry: pick(undatedCountries),
      pageCountry: pick(visitedCountries),
    );
  });

  /// Marks today's all-done moment as shown.
  Future<void> markMomentShown() async {
    try {
      await _serial(() async {
        final day = await _store.loadDay(todayLocal(_now()));
        if (day != null && !day.momentShown) {
          await _store.saveDay(day.copyWith(momentShown: true));
        }
      });
    } catch (_) {}
  }

  /// Claims the all-done reward once per day: quest day, XP inside the
  /// side-quest cap, and the monthly badge on the 10th quest day.
  Future<QuestDayState> _settle(
    QuestDayState day,
    Set<QuestEvent> events,
  ) async {
    if (day.rewarded || !QuestEngine.allDone(day.quests, events)) return day;
    final now = _now();
    var next = day.copyWith(rewarded: true);
    // Save first so a crash mid-reward can never award twice.
    await _store.saveDay(next);
    await _store.addQuestDay(day.date);
    var xp = 0;
    try {
      xp = await _ref
          .read(xpNotifierProvider.notifier)
          .awardCapped(
            reason: XpReason.sideQuest,
            source: 'daily_quests',
            at: now,
          );
    } catch (_) {}
    next = next.copyWith(rewardXp: xp);
    final month = QuestEngine.monthKey(now.year, now.month);
    final count = QuestEngine.questDaysInMonth(
      await _store.questDays(),
      now.year,
      now.month,
    );
    final badges = await _store.monthBadges();
    if (QuestEngine.monthlyBadgeDue(
          questDays: count,
          alreadyAwarded: badges.containsKey(month),
        ) &&
        await _store.awardMonthBadge(month, now)) {
      next = next.copyWith(badgeMonth: month);
      _refresh(questMonthBadgesProvider);
    }
    await _store.saveDay(next);
    _ref.read(questFeedbackProvider).allDone();
    return next;
  }
}

final questTrackerProvider = Provider<QuestTracker>(QuestTracker.new);

/// Today's quests for the Play hub.
final dailyQuestsProvider = FutureProvider.autoDispose<DailyQuestsView>((
  ref,
) async {
  final visits = await ref.watch(effectiveVisitsProvider.future);
  final trips = await ref.watch(tripListProvider.future);
  final codes = [for (final v in visits) v.countryCode]..sort();
  final tripCodes = {for (final t in trips) t.countryCode};
  final undated = [
    for (final c in codes)
      if (!tripCodes.contains(c)) c,
  ];
  final photoTrips = [
    for (final t in trips)
      if (t.photoCount > 0) t,
  ]..sort((a, b) => a.id.compareTo(b.id));
  return ref
      .read(questTrackerProvider)
      .load(
        QuestEligibility(
          visitedCountries: codes.length,
          tripsWithPhotos: photoTrips.length,
          undatedCountries: undated.length,
        ),
        photoTrips: photoTrips,
        undatedCountries: undated,
        visitedCountries: codes,
      );
});

/// The monthly quest badges earned, keyed by badge id (surprise-badge
/// engine, M335), for badge galleries.
final questMonthBadgesProvider = FutureProvider<Map<String, SurpriseUnlock>>((
  ref,
) async {
  final awarded = await ref.watch(questStoreProvider).monthBadges();
  return SurpriseBadgeEngine.questMonthUnlocks(awarded);
});

/// Records [event] once when this widget first appears (M360), e.g. a
/// memory sheet opening. Renders [child] unchanged.
class QuestEventOnOpen extends ConsumerStatefulWidget {
  const QuestEventOnOpen({super.key, required this.event, required this.child});

  final QuestEvent event;
  final Widget child;

  @override
  ConsumerState<QuestEventOnOpen> createState() => _QuestEventOnOpenState();
}

class _QuestEventOnOpenState extends ConsumerState<QuestEventOnOpen> {
  @override
  void initState() {
    super.initState();
    recordQuestEvent(ref.read, widget.event);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
