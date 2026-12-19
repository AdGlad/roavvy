import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/play/daily_quests.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late RoavvyDatabase db;
  late ProviderContainer container;
  late DateTime now;

  const elig = QuestEligibility(
    visitedCountries: 4,
    tripsWithPhotos: 3,
    undatedCountries: 1,
  );

  ProviderContainer make({bool habit = true}) {
    final c = ProviderContainer(
      overrides: [
        uxV3FlagsProvider.overrideWithValue(UxV3Flags(habit: habit)),
        xpNotifierProvider.overrideWith((_) => XpNotifier(XpRepository(db))),
        questClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = RoavvyDatabase(NativeDatabase.memory());
    now = DateTime(2026, 12, 19, 10);
    container = make();
    // Let the XP notifier load.
    container.read(xpNotifierProvider);
    await Future<void>.delayed(Duration.zero);
  });

  tearDown(() async => db.close());

  QuestTracker tracker() => container.read(questTrackerProvider);

  Future<void> completeAll(List<QuestKind> quests) async {
    for (final q in quests) {
      await tracker().record(q.event);
    }
  }

  test('selection is fixed for the day and matches the engine', () async {
    final a = await tracker().load(elig);
    expect(a.quests, QuestEngine.select(date: '2026-12-19', eligibility: elig));
    // Eligibility changing mid-day does not reshuffle today's quests.
    final b = await tracker().load(const QuestEligibility());
    expect(b.quests, a.quests);
    // A new day picks again.
    now = DateTime(2026, 12, 20, 10);
    final c = await tracker().load(const QuestEligibility());
    expect(c.quests, isNot(contains(QuestKind.openMemory)));
  });

  test(
    'events complete quests, including ones before the hub opened',
    () async {
      final quests = QuestEngine.select(date: '2026-12-19', eligibility: elig);
      await tracker().record(quests.first.event); // before selection
      var v = await tracker().load(elig);
      expect(v.done, {quests.first});
      // An event for a quest not offered today changes nothing.
      final other = QuestKind.values.firstWhere(
        (k) => !quests.contains(k) && k != QuestKind.scanPhotos,
      );
      await tracker().record(other.event);
      v = await tracker().load(elig);
      expect(v.done, {quests.first});
      expect(v.allDone, isFalse);
      expect(v.day.rewarded, isFalse);
    },
  );

  test('all 3 done: +10 XP once, the moment shows once', () async {
    final v0 = await tracker().load(elig);
    await completeAll(v0.quests);
    final v = await tracker().load(elig);
    expect(v.allDone, isTrue);
    expect(v.day.rewardXp, 10);
    expect(v.showMoment, isTrue);
    expect(container.read(xpNotifierProvider).totalXp, 10);

    await completeAll(v0.quests);
    await tracker().markMomentShown();
    final again = await tracker().load(elig);
    expect(again.showMoment, isFalse);
    expect(container.read(xpNotifierProvider).totalXp, 10);
    expect(await container.read(questStoreProvider).questDays(), [
      '2026-12-19',
    ]);
  });

  test('XP stays inside the 30/day side-quest cap', () async {
    final xp = container.read(xpNotifierProvider.notifier);
    // Heritage play day and a World Leap run already earned 20 today.
    await xp.awardCapped(reason: XpReason.sideQuest, source: 'h', at: now);
    await xp.awardCapped(reason: XpReason.sideQuest, source: 'w', at: now);
    final v0 = await tracker().load(elig);
    await completeAll(v0.quests);
    expect((await tracker().load(elig)).day.rewardXp, 10);
    expect(container.read(xpNotifierProvider).totalXp, 30);

    // Next day: the cap is already full before quests finish.
    now = DateTime(2026, 12, 20, 10);
    for (var i = 0; i < 3; i++) {
      await xp.awardCapped(reason: XpReason.sideQuest, source: 'x', at: now);
    }
    final v1 = await tracker().load(elig);
    await completeAll(v1.quests);
    final done = await tracker().load(elig);
    expect(done.day.rewarded, isTrue);
    expect(done.day.rewardXp, 0);
    expect(container.read(xpNotifierProvider).totalXp, 60);
  });

  test('monthly badge on the 10th quest day, awarded once', () async {
    SharedPreferences.setMockInitialValues({
      QuestStore.kQuestDaysKey: [
        for (var d = 1; d <= 9; d++) '2026-12-${d.toString().padLeft(2, '0')}',
        '2026-11-30',
      ],
    });
    final v0 = await tracker().load(elig);
    expect(v0.monthQuestDays, 9);
    expect(v0.monthBadgeEarned, isFalse);
    await completeAll(v0.quests);
    final v = await tracker().load(elig);
    expect(v.monthQuestDays, 10);
    expect(v.monthBadgeEarned, isTrue);
    expect(v.day.badgeMonth, '2026-12');
    final badges = await container.read(questMonthBadgesProvider.future);
    expect(badges.keys, ['surprise_quest_month_2026_12']);

    // An 11th quest day does not award it again.
    now = DateTime(2026, 12, 20, 10);
    final v1 = await tracker().load(elig);
    await completeAll(v1.quests);
    final w = await tracker().load(elig);
    expect(w.monthQuestDays, 11);
    expect(w.day.badgeMonth, isNull);
    expect((await container.read(questStoreProvider).monthBadges()).keys, [
      '2026-12',
    ]);
  });

  test('recordQuestEvent is a no-op with ux_v3_habit off', () async {
    final off = make(habit: false);
    recordQuestEvent(off.read, QuestEvent.shareCompleted);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await off.read(questStoreProvider).events('2026-12-19'), isEmpty);

    recordQuestEvent(container.read, QuestEvent.shareCompleted);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await container.read(questStoreProvider).events('2026-12-19'), {
      QuestEvent.shareCompleted,
    });
  });
}
