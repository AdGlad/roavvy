import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/badges/badges_providers.dart';
import 'package:mobile_flutter/features/celebration/rewards_seen_store.dart';
import 'package:mobile_flutter/features/journey/records_providers.dart';
import 'package:mobile_flutter/features/scan/scan_session.dart';
import 'package:mobile_flutter/features/xp/level_up_celebrator.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// M363: record (+40) and surprise badge (+60) XP outside a scan.
void main() {
  late RoavvyDatabase db;
  late XpRepository repo;
  var records = <String, PersonalRecord>{};
  var surprises = <String, SurpriseUnlock>{};

  final record = PersonalRecord(
    id: PersonalRecordIds.longestTrip,
    value: 18,
    setAt: DateTime.utc(2024, 4, 20),
    tripIds: const ['t1'],
  );
  final surprise = SurpriseUnlock(
    badgeId: SurpriseBadgeIds.islandHopper,
    unlockedAt: DateTime.utc(2024, 4, 10),
    tripIds: const ['t1'],
  );

  setUp(() {
    db = RoavvyDatabase(NativeDatabase.memory());
    repo = XpRepository(db);
    records = {};
    surprises = {};
  });
  tearDown(() => db.close());

  ProviderContainer make({UxV3Flags flags = UxV3Flags.allOn}) {
    final c = ProviderContainer(
      overrides: [
        uxV3FlagsProvider.overrideWithValue(flags),
        xpRepositoryProvider.overrideWithValue(repo),
        personalRecordsProvider.overrideWith((_) async => records),
        surpriseBadgesProvider.overrideWith((_) async => surprises),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  void seeded() => SharedPreferences.setMockInitialValues({
    RewardsSeenStore.kSeededKey: true,
  });

  test('awards a new record and surprise once each', () async {
    seeded();
    final c = make();
    final sources = <String>[];
    c
        .read(xpNotifierProvider.notifier)
        .awards
        .listen((a) => sources.add(a.source));
    records = {record.id: record};
    surprises = {surprise.badgeId: surprise};
    c.invalidate(personalRecordsProvider);
    c.invalidate(surpriseBadgesProvider);

    await c.read(badgeRewardsSyncProvider).run();
    await c.read(badgeRewardsSyncProvider).run();

    expect(await repo.totalXp(), 40 + 60);
    final events = await repo.loadAll();
    expect(events.map((e) => e.reason).toSet(), {
      XpReason.recordSet,
      XpReason.surpriseBadge,
    });
    expect(sources, ['badges:record', 'badges:surprise']);
    // Not scan-owned, so the level-up check plays any level they reach.
    expect(sources.any(LevelUpCelebrator.isScanOwned), isFalse);
  });

  test('a scan that already awarded them is not paid twice', () async {
    seeded();
    final c = make();
    records = {record.id: record};
    // The scan's celebration got there first with the same keys.
    await c
        .read(xpNotifierProvider.notifier)
        .awardOnce(
          key: recordXpKey(record),
          reason: XpReason.recordSet,
          source: 'celebration:record',
        );
    await c.read(badgeRewardsSyncProvider).run();
    expect(await repo.totalXp(), 40);
  });

  test('beating a record awards again for the new value', () async {
    seeded();
    final c = make();
    records = {record.id: record};
    await c.read(badgeRewardsSyncProvider).run();
    final beaten = PersonalRecord(
      id: record.id,
      value: 25,
      setAt: DateTime.utc(2025, 1, 30),
      tripIds: const ['t2'],
    );
    records = {beaten.id: beaten};
    c.invalidate(personalRecordsProvider);
    await c.read(badgeRewardsSyncProvider).run();
    expect(await repo.totalXp(), 80);
  });

  test('before the first scan seeds, history stays silent', () async {
    SharedPreferences.setMockInitialValues({});
    final c = make();
    records = {record.id: record};
    await c.read(badgeRewardsSyncProvider).run();
    expect(await repo.totalXp(), 0);
    expect(await RewardsSeenStore().isSeeded(), isFalse);
  });

  test('nothing while a scan is running', () async {
    seeded();
    final c = make();
    records = {record.id: record};
    c.read(scanSessionProvider.notifier).start();
    await c.read(badgeRewardsSyncProvider).run();
    expect(await repo.totalXp(), 0);
  });

  test('flag off: unchanged (nothing awarded)', () async {
    seeded();
    final c = make(flags: UxV3Flags.off);
    records = {record.id: record};
    surprises = {surprise.badgeId: surprise};
    await c.read(badgeRewardsSyncProvider).run();
    expect(await repo.totalXp(), 0);
  });
}
