import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/world_leap/application/world_leap_analytics_service.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel.dart';
import 'package:mobile_flutter/features/journey/recap/recap_analytics.dart';
import 'package:mobile_flutter/features/journey/recap/recap_script.dart';
import 'package:mobile_flutter/features/journey/recap/recap_share_reward.dart';
import 'package:mobile_flutter/features/journey/recap/slides/recap_share_slide.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/share_card/share_card_data.dart';
import 'package:mobile_flutter/features/share_card/year_in_travel_style.dart';
import 'package:mobile_flutter/features/xp/xp_event.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(String id, String cc, DateTime start, int nights) =>
    TripRecord(
      id: id,
      countryCode: cc,
      startedOn: start,
      endedOn: DateTime(start.year, start.month, start.day + nights),
      photoCount: 3,
      isManual: false,
    );

final _trips = [
  _trip('a', 'FR', DateTime(2025, 5, 1), 3),
  _trip('b', 'ES', DateTime(2026, 4, 1), 21),
  _trip('c', 'JP', DateTime(2026, 9, 1), 5),
];

YearInTravelData _year([List<TripRecord>? trips]) =>
    YearInTravelData.build(trips ?? _trips, 2026, gapDays: 3);

class _RecordingLogger implements IAnalyticsLogger {
  final events = <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, parameters));
  }
}

/// Counts claims; unlocks only the first per year (like the XP table).
class _FakeReward implements RecapShareReward {
  final claims = <int>[];

  @override
  Future<RecapShareUnlock?> claim(int year, {DateTime? at}) async {
    final first = !claims.contains(year);
    claims.add(year);
    return first
        ? RecapShareUnlock(badge: yearInTravelBadge(year), xp: 30)
        : null;
  }
}

/// A solid red image, to spot a photo on a rendered card.
Future<ui.Image> _red() async {
  final r = ui.PictureRecorder();
  Canvas(r).drawRect(
    const Rect.fromLTWH(0, 0, 8, 8),
    Paint()..color = const Color(0xFFFF0000),
  );
  return r.endRecording().toImage(8, 8);
}

/// The card's top-left pixel (red channel, green channel).
Future<(int, int)> _corner(YearInTravelSlideStyle s) async {
  const size = Size(108, 192);
  final r = ui.PictureRecorder();
  s.paintSlide(Canvas(r), size, share: true);
  final img = await r.endRecording().toImage(108, 192);
  final bytes = (await img.toByteData())!;
  // Below the top share band, at the left edge.
  final o = (120 * 108 + 2) * 4;
  return (bytes.getUint8(o), bytes.getUint8(o + 1));
}

void main() {
  group('share to unlock (XP table)', () {
    late RoavvyDatabase db;
    late ProviderContainer c;

    setUp(() async {
      db = RoavvyDatabase(NativeDatabase.memory());
      c = ProviderContainer(
        overrides: [xpRepositoryProvider.overrideWithValue(XpRepository(db))],
      );
      await Future<void>.delayed(Duration.zero);
    });

    tearDown(() async {
      c.dispose();
      await db.close();
    });

    test('award table and key', () {
      expect(xpAmountFor(XpReason.recapShared), 30);
      expect(XpAwardKeys.recapShared(2026), 'recap:shared:2026');
      expect(XpAwardKeys.yearOfRecapShared('recap:shared:2026'), 2026);
      expect(XpAwardKeys.yearOfRecapShared('share:trip:x'), isNull);
    });

    test('sharing twice awards once; another year awards again', () async {
      final reward = c.read(recapShareRewardProvider);
      final first = await reward.claim(2026);
      expect(first, isNotNull);
      expect(first!.xp, 30);
      expect(first.badge.id, SurpriseBadgeIds.yearInTravel(2026));
      expect(first.badge.title, '2026 in Travel');

      expect(await reward.claim(2026), isNull);
      expect(await c.read(xpRepositoryProvider).totalXp(), 30);

      expect(await reward.claim(2025), isNotNull);
      expect(await c.read(xpRepositoryProvider).totalXp(), 60);
    });

    test('a replayed (offline) award with the same key is a no-op', () async {
      await c.read(recapShareRewardProvider).claim(2026);
      final again = await c
          .read(xpNotifierProvider.notifier)
          .awardOnce(
            key: XpAwardKeys.recapShared(2026),
            reason: XpReason.recapShared,
            source: 'replay',
          );
      expect(again, 0);
      expect(await c.read(xpRepositoryProvider).totalXp(), 30);
    });

    test('the badge appears once shared, one per year', () async {
      expect(await c.read(recapShareBadgesProvider.future), isEmpty);
      final reward = c.read(recapShareRewardProvider);
      await reward.claim(2026);
      await reward.claim(2026);
      await reward.claim(2024);
      final badges = await c.read(recapShareBadgesProvider.future);
      expect(badges.keys, {
        SurpriseBadgeIds.yearInTravel(2026),
        SurpriseBadgeIds.yearInTravel(2024),
      });
    });
  });

  group('share slide script', () {
    test('the share slide ends the story and waits for input', () {
      final s = RecapScript.build(_year());
      expect(s.last.kind, RecapSlideKind.share);
      expect(s.last.waitsForInput, isTrue);
      expect(s.where((x) => x.kind == RecapSlideKind.share), hasLength(1));
      final home = RecapScript.build(
        _year([_trip('a', 'FR', DateTime(2024, 5, 1), 3)]),
      );
      expect(home.last.kind, RecapSlideKind.share);
    });

    test('options: persona, trip of the year, numbers, Share all', () {
      expect(RecapShareCards.optionsFor(_year()), [
        RecapShareOption.persona,
        RecapShareOption.tripOfYear,
        RecapShareOption.numbers,
        RecapShareOption.all,
      ]);
      expect(
        RecapShareCards.optionsFor(
          _year([_trip('a', 'FR', DateTime(2024, 5, 1), 3)]),
        ),
        [RecapShareOption.persona, RecapShareOption.all],
      );
    });

    test('trip of the year: the chosen trip, else the biggest', () {
      final d = _year();
      expect(
        RecapShareCards.tripOfYear(d, RecapChoices.empty),
        same(d.biggestTrip),
      );
      final jp = RecapShareCards.tripOfYear(
        d,
        const RecapChoices(tripOfYearId: 'c'),
      );
      expect(jp!.countryCodes, ['JP']);
      final card =
          RecapShareCards.cardsFor(
            RecapShareOption.tripOfYear,
            d,
            choices: const RecapChoices(tripOfYearId: 'c'),
          ).single;
      expect(card.kind, YearSlideKind.biggestTrip);
      expect(card.trip, same(jp));
      expect(card.id, 'year_2026_biggestTrip_toy');
      expect(
        RecapShareCards.tripOfYear(d, const RecapChoices(tripOfYearId: 'zz')),
        same(d.biggestTrip),
      );
    });
  });

  group('photos on share cards', () {
    testWidgets('cards never carry the unpicked hero photo', (tester) async {
      await tester.runAsync(() async {
        final red = await _red();
        final d = _year();
        final story = [
          YearInTravelSlideStyle(
            d,
            YearSlideKind.biggestTrip,
            assets: RecapSlideAssets(heroPhoto: red),
          ),
        ];
        for (final o in RecapShareOption.values) {
          for (final card in RecapShareCards.cardsFor(
            o,
            d,
            assets: RecapSlideAssets(heroPhoto: red),
            story: story,
          )) {
            expect(card.assets.heroPhoto, isNull, reason: o.name);
          }
        }

        // Drawn: a hero photo never reaches the share card...
        final hero = await _corner(
          YearInTravelSlideStyle(
            d,
            YearSlideKind.biggestTrip,
            assets: RecapSlideAssets(heroPhoto: red),
          ),
        );
        // ...a picked one does.
        final picked = await _corner(
          YearInTravelSlideStyle(
            d,
            YearSlideKind.biggestTrip,
            assets: RecapSlideAssets(pickedPhoto: red),
          ),
        );
        expect(picked.$1, greaterThan(picked.$2 + 30));
        expect(hero.$1 > hero.$2 + 30, isFalse);
      });
    });
  });

  group('share slide on screen', () {
    Widget app(
      _RecordingLogger log,
      _FakeReward reward, {
      required List<List<String>> exported,
    }) => ProviderScope(
      overrides: [
        journeyFlagsProvider.overrideWithValue(
          const JourneyFlags(phase1: true, phase2: true, phase3: true),
        ),
        tripListProvider.overrideWith((ref) async => _trips),
        journeyTripUnitGapDaysProvider.overrideWithValue(3),
        recapTimingProvider.overrideWithValue(const RecapTiming()),
        // The guess experiment (M349) is covered in recap_interactions_test.
        recapGuessEnabledProvider.overrideWithValue(false),
        recapWorldMapProvider.overrideWithValue(null),
        recapFlagAssetsProvider.overrideWith(
          (ref, year) async => RecapSlideAssets.none,
        ),
        recapHeroPhotoProvider.overrideWith((ref, year) async => null),
        recapPickedPhotoProvider.overrideWith((ref, year) async => null),
        recapTripOfYearColoursProvider.overrideWith((ref, year) async => {}),
        yearInTravelClockProvider.overrideWithValue(
          () => DateTime(2026, 12, 17),
        ),
        recapAnalyticsProvider.overrideWithValue(RecapAnalytics(log)),
        recapShareRewardProvider.overrideWithValue(reward),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: YearInTravelScreen(
            year: 2026,
            export: (slides, ShareCardData mapData) async {
              final ids = [for (final s in slides) s.id];
              exported.add(ids);
              return [for (final id in ids) '/tmp/$id.png'];
            },
            send: (paths, text, origin) async {},
          ),
        ),
      ),
    );

    Future<void> pumps(WidgetTester tester, [int n = 4]) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('shares the persona by default, awards once, logs shares', (
      tester,
    ) async {
      final log = _RecordingLogger();
      final reward = _FakeReward();
      final exported = <List<String>>[];
      await tester.pumpWidget(app(log, reward, exported: exported));
      await pumps(tester);
      final n = RecapScript.build(_year()).length;
      for (var i = 0; i < n - 1; i++) {
        await tester.tap(find.byKey(const Key('yit_next')));
        await pumps(tester, 3);
      }
      expect(find.byKey(const Key('recap_share_slide')), findsOneWidget);
      // The share slide has its own Share; the slide actions are hidden.
      expect(find.byKey(const Key('yit_share')), findsNothing);
      expect(find.text('Done'), findsOneWidget);
      // Tee offer only after a share (and never with commerce off).
      expect(find.byKey(const Key('recap_share_tee')), findsNothing);

      await tester.tap(find.byKey(const Key('recap_share_send')));
      await pumps(tester);
      expect(exported.last, ['year_2026_persona']);
      expect(reward.claims, [2026]);
      expect(find.byKey(const Key('recap_share_unlock')), findsOneWidget);
      expect(find.text('2026 in Travel'), findsOneWidget);
      expect(find.byKey(const Key('recap_share_tee')), findsNothing);

      await tester.tap(find.byKey(const Key('recap_share_option_numbers')));
      await pumps(tester, 1);
      await tester.tap(find.byKey(const Key('recap_share_send')));
      await pumps(tester);
      expect(exported.last, ['year_2026_numbers']);

      await tester.tap(find.byKey(const Key('recap_share_option_all')));
      await pumps(tester, 1);
      await tester.tap(find.byKey(const Key('recap_share_send')));
      await pumps(tester);
      // Every painted card (not the share or M349 interactive slides).
      expect(
        exported.last,
        hasLength(
          RecapScript.build(
            _year(),
          ).where((x) => yearSlideKindOf(x.kind) != null).length,
        ),
      );

      final shares = [
        for (final e in log.events)
          if (e.$1 == 'recap_share') e.$2['kind'],
      ];
      expect(shares, ['persona', 'numbers', 'all']);
      expect(reward.claims, [2026, 2026, 2026]);

      // Let the unlock beat time out, then Done closes.
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const Key('recap_share_unlock')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
