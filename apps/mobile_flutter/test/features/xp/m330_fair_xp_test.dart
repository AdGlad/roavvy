import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/xp/share_xp.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:mobile_flutter/features/xp/xp_notifier.dart';

/// M330 "Fair XP" rules (ADR-197).
void main() {
  late RoavvyDatabase db;
  late XpRepository repo;
  late XpNotifier notifier;

  setUp(() async {
    db = RoavvyDatabase(NativeDatabase.memory());
    repo = XpRepository(db);
    notifier = XpNotifier(repo);
    await Future<void>.delayed(Duration.zero); // let _init settle
  });

  tearDown(() async {
    notifier.dispose();
    await db.close();
  });

  group('award table', () {
    test('existing amounts unchanged, reserved reasons have values', () {
      expect(xpAmountFor(XpReason.newCountry), 50);
      expect(xpAmountFor(XpReason.scanCompleted), 25);
      expect(xpAmountFor(XpReason.share), 30);
      expect(xpAmountFor(XpReason.regionCompleted), 100);
      expect(xpAmountFor(XpReason.recordSet), 40);
      expect(xpAmountFor(XpReason.surpriseBadge), 60);
      expect(xpAmountFor(XpReason.sideQuest), 10);
      expect(kXpDailyCaps[XpReason.sideQuest], 30);
    });

    test('level thresholds unchanged', () {
      expect(kXpThresholds, [0, 100, 250, 500, 1000, 2000, 4000, 8000]);
    });
  });

  group('scan XP', () {
    test('rewards a new trip or a new country', () {
      expect(scanXpFor(newTripCount: 1, newCountryCount: 0), 25);
      expect(scanXpFor(newTripCount: 0, newCountryCount: 2), 25);
      expect(scanXpFor(newTripCount: 3, newCountryCount: 1), 25);
    });

    test('a repeated scan with nothing new gives 0', () async {
      expect(scanXpFor(newTripCount: 0, newCountryCount: 0), 0);

      await notifier.award(
        XpEvent(
          id: 'scan-1',
          reason: XpReason.scanCompleted,
          amount: scanXpFor(newTripCount: 0, newCountryCount: 0),
          awardedAt: DateTime.utc(2026, 12, 17),
        ),
        source: 'test',
      );
      expect(await repo.totalXp(), 0);
      expect(await repo.loadAll(), isEmpty);
    });
  });

  group('share XP', () {
    test('second share of the same trip gives 0', () async {
      final first = await notifier.awardOnce(
        key: XpAwardKeys.shareTrip('FR_2024-06-01'),
        reason: XpReason.share,
        source: 'test',
      );
      final second = await notifier.awardOnce(
        key: XpAwardKeys.shareTrip('FR_2024-06-01'),
        reason: XpReason.share,
        source: 'test',
      );
      final other = await notifier.awardOnce(
        key: XpAwardKeys.shareTrip('IT_2024-07-01'),
        reason: XpReason.share,
        source: 'test',
      );
      expect(first, 30);
      expect(second, 0);
      expect(other, 30);
      expect(await repo.totalXp(), 60);
    });

    test('map share twice on the same day awards once', () async {
      final morning = DateTime(2026, 12, 17, 9);
      final evening = DateTime(2026, 12, 17, 21);
      final tomorrow = DateTime(2026, 12, 18, 9);
      final a = await notifier.awardOnce(
        key: XpAwardKeys.shareMap(morning),
        reason: XpReason.share,
        source: 'test',
        at: morning,
      );
      final b = await notifier.awardOnce(
        key: XpAwardKeys.shareMap(evening),
        reason: XpReason.share,
        source: 'test',
        at: evening,
      );
      final c = await notifier.awardOnce(
        key: XpAwardKeys.shareMap(tomorrow),
        reason: XpReason.share,
        source: 'test',
        at: tomorrow,
      );
      expect([a, b, c], [30, 0, 30]);
      expect(await repo.totalXp(), 60);
      expect(notifier.state.totalXp, 60);
    });

    test('a dismissed share earns nothing; success/unavailable do', () {
      // Matches the Map share, which awards whenever the sheet returns.
      expect(
        shareEarnsXp(const ShareResult('', ShareResultStatus.dismissed)),
        isFalse,
      );
      expect(
        shareEarnsXp(const ShareResult('x', ShareResultStatus.success)),
        isTrue,
      );
      expect(
        shareEarnsXp(
          const ShareResult(
            'dev.fluttercommunity.plus/share/unavailable',
            ShareResultStatus.unavailable,
          ),
        ),
        isTrue,
      );
    });

    test('journey card share is once per day, separate from map', () async {
      final day = DateTime(2026, 12, 17, 12);
      expect(XpAwardKeys.shareJourney(day), isNot(XpAwardKeys.shareMap(day)));
      final a = await notifier.awardOnce(
        key: XpAwardKeys.shareJourney(day),
        reason: XpReason.share,
        source: 'test',
      );
      final b = await notifier.awardOnce(
        key: XpAwardKeys.shareJourney(day),
        reason: XpReason.share,
        source: 'test',
      );
      expect([a, b], [30, 0]);
    });
  });

  group('regionCompleted', () {
    test('region bonus fires once per region achievement', () async {
      final first = await notifier.awardRegionBonuses({
        'region_mediterranean',
        'countries_10', // not a region achievement — ignored
      }, source: 'test');
      final again = await notifier.awardRegionBonuses({
        'region_mediterranean',
      }, source: 'test');
      expect(first, 100);
      expect(again, 0);

      final events = await repo.loadAll();
      expect(events, hasLength(1));
      expect(events.single.reason, XpReason.regionCompleted);
      expect(events.single.amount, 100);

      final second = await notifier.awardRegionBonuses({
        'region_southeast_asia',
      }, source: 'test');
      expect(second, 100);
      expect(await repo.totalXp(), 200);
    });
  });

  test('never reduces an existing total', () async {
    await notifier.award(
      XpEvent(
        id: 'legacy',
        reason: XpReason.scanCompleted,
        amount: 25,
        awardedAt: DateTime.utc(2025),
      ),
    );
    await notifier.award(
      XpEvent(
        id: 'zero',
        reason: XpReason.scanCompleted,
        amount: 0,
        awardedAt: DateTime.utc(2026),
      ),
    );
    expect(await repo.totalXp(), 25);
  });
}
