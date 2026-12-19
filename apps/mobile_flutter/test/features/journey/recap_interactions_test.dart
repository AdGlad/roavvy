import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/journey/journey_feedback.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel.dart';
import 'package:mobile_flutter/features/journey/recap/recap_analytics.dart';
import 'package:mobile_flutter/features/journey/recap/recap_beat.dart';
import 'package:mobile_flutter/features/journey/recap/recap_choices_store.dart';
import 'package:mobile_flutter/features/journey/recap/recap_photos.dart';
import 'package:mobile_flutter/features/journey/recap/recap_player.dart';
import 'package:mobile_flutter/features/journey/recap/recap_script.dart';
import 'package:mobile_flutter/features/journey/recap/slides/recap_guess_slide.dart';
import 'package:mobile_flutter/features/journey/recap/slides/recap_share_slide.dart';
import 'package:mobile_flutter/features/journey/recap/slides/recap_trip_of_year_slide.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/share_card/share_card_data.dart';
import 'package:mobile_flutter/features/share_card/share_card_style.dart';
import 'package:mobile_flutter/features/share_card/year_in_travel_style.dart';
import 'package:mobile_flutter/features/world_leap/application/world_leap_analytics_service.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Log implements IAnalyticsLogger {
  final events = <(String, Map<String, Object>)>[];
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async =>
      events.add((name, parameters));
}

/// Counts image draws: a photo "drawn on a card" is a drawImage* call.
class _SpyCanvas implements Canvas {
  int images = 0;
  @override
  void drawImageRect(ui.Image i, Rect s, Rect d, Paint p) => images++;
  @override
  void drawImage(ui.Image i, Offset o, Paint p) => images++;
  @override
  void drawImageNine(ui.Image i, Rect c, Rect d, Paint p) => images++;
  @override
  int getSaveCount() => 1;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

TripRecord _trip(String id, String cc, DateTime start, int nights) =>
    TripRecord(
      id: id,
      countryCode: cc,
      startedOn: start,
      endedOn: DateTime(start.year, start.month, start.day + nights),
      photoCount: 3,
      isManual: false,
    );

/// Three 2026 trips (ES the biggest), FR, IT and ES this year.
final _trips = [
  _trip('a', 'FR', DateTime(2026, 2, 1), 3),
  _trip('b', 'ES', DateTime(2026, 4, 1), 21),
  _trip('c', 'IT', DateTime(2026, 8, 1), 5),
];

final _data = YearInTravelData.build(_trips, 2026);

Future<ui.Image> _image() async {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawRect(
    const Rect.fromLTWH(0, 0, 8, 8),
    Paint()..color = const Color(0xFFFF0000),
  );
  return rec.endRecording().toImage(8, 8);
}

CelebrationModeNotifier _mode() => CelebrationModeNotifier(
  CelebrationModeStore(prefs: () async => throw StateError('no prefs')),
)..set(CelebrationMode.full);

Widget _app({
  required Widget child,
  bool guess = true,
  _Log? log,
  List<RecapHaptic>? haptics,
  List<String> photoIds = const [],
  ui.Image? hero,
}) => ProviderScope(
  overrides: [
    journeyFlagsProvider.overrideWithValue(
      const JourneyFlags(phase1: true, phase2: true, phase3: true),
    ),
    tripListProvider.overrideWith((ref) async => _trips),
    journeyTripUnitGapDaysProvider.overrideWithValue(3),
    recapTimingProvider.overrideWithValue(const RecapTiming()),
    recapGuessEnabledProvider.overrideWithValue(guess),
    recapWorldMapProvider.overrideWithValue(null),
    recapFlagAssetsProvider.overrideWith(
      (ref, year) async => RecapSlideAssets.none,
    ),
    recapHeroPhotoProvider.overrideWith((ref, year) async => hero),
    recapYearPhotoIdsProvider.overrideWith((ref, year) async => photoIds),
    recapTripFirstPhotoProvider.overrideWith((ref, id) async => null),
    recapCountryFirstPhotoProvider.overrideWith((ref, k) async => null),
    yearInTravelClockProvider.overrideWithValue(() => DateTime(2026, 12, 17)),
    celebrationModeProvider.overrideWith((ref) => _mode()),
    recapHapticsProvider.overrideWithValue((h) async => haptics?.add(h)),
    journeySoundPlayerProvider.overrideWithValue((_) async {}),
    recapAnalyticsProvider.overrideWithValue(RecapAnalytics(log ?? _Log())),
  ],
  child: MaterialApp(home: Scaffold(body: child)),
);

Future<void> _pumps(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RecapChoices', () {
    test('json round trip; caps photos at 4; tolerates junk', () {
      final c = const RecapChoices().copyWith(
        guess: 7,
        tripOfYearId: 'c',
        pickedPhotoIds: ['1', '2', '3', '4', '5'],
        shared: true,
      );
      expect(c.pickedPhotoIds, ['1', '2', '3', '4']);
      expect(RecapChoices.fromJson(c.toJson()), c);
      expect(
        RecapChoices.fromJson({'guess': 'x', 'pickedPhotoIds': 3}),
        RecapChoices.empty,
      );
    });

    test('trip of the year defaults to the biggest trip and can change', () {
      expect(RecapChoices.empty.tripOfYear(_data), _data.biggestTrip);
      expect(_data.biggestTrip!.countryCodes, ['ES']);
      final it = _data.trips.firstWhere((u) => u.countryCodes.first == 'IT');
      final c = RecapChoices(tripOfYearId: recapTripUnitId(it));
      expect(c.tripOfYear(_data), it);
      // A stale id falls back to the biggest trip.
      expect(
        const RecapChoices(tripOfYearId: 'gone').tripOfYear(_data),
        _data.biggestTrip,
      );
    });

    test('choices persist across launches (a new store reads them)', () async {
      final c1 = ProviderContainer();
      addTearDown(c1.dispose);
      await c1.read(recapChoicesProvider(2026).future);
      final n = c1.read(recapChoicesProvider(2026).notifier);
      await n.setGuess(5);
      await n.setTripOfYear('c');
      await n.setPickedPhotos(['p1', 'p2']);
      await n.markShared();

      // "Relaunch": a fresh container and store over the same prefs.
      final c2 = ProviderContainer();
      addTearDown(c2.dispose);
      final loaded = await c2.read(recapChoicesProvider(2026).future);
      expect(
        loaded,
        const RecapChoices(
          guess: 5,
          tripOfYearId: 'c',
          pickedPhotoIds: ['p1', 'p2'],
          shared: true,
        ),
      );
      // Per year.
      expect(
        await c2.read(recapChoicesProvider(2025).future),
        RecapChoices.empty,
      );
    });
  });

  test('M350 share reads the store: cover and picked photos', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    await c.read(recapChoicesProvider(2026).future);
    final n = c.read(recapChoicesProvider(2026).notifier);
    await n.setTripOfYear('c');
    await n.setPickedPhotos(['p9']);
    final share = await c.read(recapShareChoicesProvider(2026).future);
    expect(share.pickedPhotoIds, ['p9']);
    expect(RecapShareCards.tripOfYear(_data, share)!.countryCodes, ['IT']);
  });

  group('Guess', () {
    test('reactions are kind and bucketed', () {
      RecapGuessReaction r(int g, int a) =>
          RecapGuessReaction.of(guess: g, actual: a);
      expect(r(5, 5).copy, 'Spot on!');
      expect(r(2, 5).copy, 'More than you thought!');
      expect(r(9, 5).copy, 'Plenty of road left');
      expect(r(3, 5).copy, 'Close!');
      expect(r(7, 5).copy, 'Close!');
      expect(recapGuessMax(3), 20);
      expect(recapGuessMax(15), 30);
    });

    test('script: experiment off → no guess; on → right after intro', () {
      expect(
        RecapScript.build(_data).map((s) => s.kind),
        isNot(contains(RecapSlideKind.guess)),
      );
      final on = RecapScript.build(_data, guessEnabled: true);
      expect(on[1].kind, RecapSlideKind.guess);
      expect(on[1].waitsForInput, isTrue);
      // A home year has no guess even with the experiment on.
      final home = YearInTravelData.build([
        _trip('x', 'FR', DateTime(2024, 1, 1), 3),
      ], 2026);
      expect(
        RecapScript.build(home, guessEnabled: true).map((s) => s.kind),
        isNot(contains(RecapSlideKind.guess)),
      );
    });

    testWidgets('lock it in: counts up, reacts, logs the bucket, saves', (
      tester,
    ) async {
      final log = _Log();
      final haptics = <RecapHaptic>[];
      await tester.pumpWidget(
        _app(
          child: const YearInTravelScreen(year: 2026),
          log: log,
          haptics: haptics,
        ),
      );
      await _pumps(tester, 3);
      await tester.tap(find.byKey(const Key('yit_next')));
      await _pumps(tester, 4);
      expect(find.byKey(const Key('recap_guess_slide')), findsOneWidget);
      // It waits: Next reads Skip, and time does not move it on.
      expect(find.text('Skip'), findsOneWidget);
      await _pumps(tester, 60);
      expect(find.byKey(const Key('recap_guess_slide')), findsOneWidget);

      // Slider 0..20 (3 countries): drag to the far left → 0.
      final slider = tester.getRect(
        find.byKey(const Key('recap_guess_slider')),
      );
      await tester.tapAt(Offset(slider.left + 2, slider.center.dy));
      await tester.pump();
      expect(find.text('0'), findsOneWidget);
      await tester.tap(find.byKey(const Key('recap_guess_lock')));
      await _pumps(tester, 12);
      expect(
        tester.widget<Text>(find.byKey(const Key('recap_guess_actual'))).data,
        '3',
      );
      expect(find.text('More than you thought!'), findsOneWidget);
      expect(haptics, contains(RecapHaptic.medium));
      expect(log.events.where((e) => e.$1 == kEventRecapGuess).single.$2, {
        'delta': 'under',
      });
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YearInTravelScreen)),
      );
      expect(c.read(recapChoicesProvider(2026)).valueOrNull?.guess, 0);

      await tester.tap(find.byKey(const Key('recap_guess_continue')));
      await _pumps(tester, 4);
      expect(find.byKey(const Key('recap_guess_slide')), findsNothing);
    });

    testWidgets('skip in one tap, nothing logged', (tester) async {
      final log = _Log();
      await tester.pumpWidget(
        _app(child: const YearInTravelScreen(year: 2026), log: log),
      );
      await _pumps(tester, 3);
      await tester.tap(find.byKey(const Key('yit_next')));
      await _pumps(tester, 4);
      expect(find.byKey(const Key('recap_guess_slide')), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await _pumps(tester, 4);
      expect(find.byKey(const Key('recap_guess_slide')), findsNothing);
      expect(log.events.where((e) => e.$1 == kEventRecapGuess), isEmpty);
    });

    testWidgets('experiment off: no guess slide', (tester) async {
      await tester.pumpWidget(
        _app(child: const YearInTravelScreen(year: 2026), guess: false),
      );
      await _pumps(tester, 3);
      await tester.tap(find.byKey(const Key('yit_next')));
      await _pumps(tester, 4);
      expect(find.byKey(const Key('recap_guess_slide')), findsNothing);
    });
  });

  group('Trip of the year', () {
    test('options: up to 6, longest first picked, in date order', () {
      final many = YearInTravelData.build(
        [
          for (var i = 0; i < 9; i++)
            _trip('t$i', 'FR', DateTime(2026, i + 1, 1), i + 1),
        ],
        2026,
        gapDays: 0,
      );
      final opts = recapTripOfYearOptions(many);
      expect(opts, hasLength(6));
      expect(opts.map((u) => u.nights).toSet(), {4, 5, 6, 7, 8, 9});
      // A pick outside the top 6 stays in the list.
      final shortest = many.trips.first;
      expect(
        recapTripOfYearOptions(
          many,
          pickedId: recapTripUnitId(shortest),
        ).contains(shortest),
        isTrue,
      );
    });

    testWidgets('defaults to the biggest; tapping a card changes it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final handle = <int>[];
      await tester.pumpWidget(
        _app(
          child: RecapPlayer(
            title: 't',
            slides: [
              RecapSlide(
                kind: RecapSlideKind.tripOfYear,
                duration: const Duration(seconds: 5),
                waitsForInput: true,
              ),
              RecapSlide(
                kind: RecapSlideKind.numbers,
                duration: const Duration(seconds: 5),
              ),
            ],
            onIndexChanged: handle.add,
            slideBuilder:
                (context, i, h) =>
                    i == 0
                        ? RecapTripOfYearSlide(data: _data, handle: h)
                        : const SizedBox(key: Key('after')),
          ),
        ),
      );
      await _pumps(tester, 3);
      final es = recapTripUnitId(_data.biggestTrip!);
      final it = recapTripUnitId(
        _data.trips.firstWhere((u) => u.countryCodes.first == 'IT'),
      );
      bool selected(String id) =>
          find
              .descendant(
                of: find.byKey(Key('recap_trip_$id')),
                matching: find.byIcon(Icons.star),
              )
              .evaluate()
              .isNotEmpty;
      expect(selected(es), isTrue);
      expect(selected(it), isFalse);

      await tester.tap(find.byKey(Key('recap_trip_$it')));
      await _pumps(tester, 2);
      expect(selected(it), isTrue);
      expect(selected(es), isFalse);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(RecapPlayer)),
      );
      final choices = c.read(recapChoicesProvider(2026)).valueOrNull!;
      expect(choices.tripOfYear(_data)!.countryCodes, ['IT']);
      // Picking a card does not move on; the button does.
      expect(handle, isEmpty);
      await tester.tap(find.byKey(const Key('recap_trip_choose')));
      await _pumps(tester, 3);
      expect(find.byKey(const Key('after')), findsOneWidget);
    });

    test('script: only with at least two trips, after the biggest trip', () {
      final kinds = RecapScript.build(_data).map((s) => s.kind).toList();
      expect(
        kinds.indexOf(RecapSlideKind.tripOfYear),
        kinds.indexOf(RecapSlideKind.biggestTrip) + 1,
      );
      final one = YearInTravelData.build([_trips[1]], 2026);
      expect(
        RecapScript.build(one).map((s) => s.kind),
        isNot(contains(RecapSlideKind.tripOfYear)),
      );
    });
  });

  group('Flip a flag', () {
    testWidgets('tapping a flag flips it and pauses the story', (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(child: const YearInTravelScreen(year: 2026), guess: false),
      );
      await _pumps(tester, 3);
      await tester.tap(find.byKey(const Key('yit_next')));
      await _pumps(tester, 20); // let the stamps land
      expect(find.byKey(const Key('recap_flag_ES')), findsOneWidget);

      await tester.tap(find.byKey(const Key('recap_flag_ES')));
      await _pumps(tester, 6);
      expect(find.byKey(const Key('recap_flip_card')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('recap_flip_dates'))).data,
        '1–22 Apr',
      );
      final player = tester.state<RecapPlayerState>(find.byType(RecapPlayer));
      expect(player.paused, isTrue);
      final at = player.index;
      // Paused: well past the slide length, it stays.
      await _pumps(tester, 80);
      expect(player.index, at);

      // Tapping the card closes it and resumes.
      await tester.tap(find.byKey(const Key('recap_flip_card')));
      await _pumps(tester, 2);
      expect(find.byKey(const Key('recap_flip_card')), findsNothing);
      expect(player.paused, isFalse);
    });
  });

  group('Photos on cards', () {
    test('forShare keeps only picked photos and never the hero', () async {
      final img = await _image();
      final assets = RecapSlideAssets(
        heroPhoto: img,
        photos: {'a': img, 'b': img, 'c': img},
      );
      final share = assets.forShare(
        const RecapChoices(pickedPhotoIds: ['b', 'zz']),
      );
      expect(share.heroPhoto, isNull);
      expect(share.photos.keys, ['b']);
      expect(assets.forShare(RecapChoices.empty).photos, isEmpty);
    });

    test('a share card never draws an unpicked photo', () async {
      final img = await _image();
      final style = YearInTravelSlideStyle(
        _data,
        YearSlideKind.biggestTrip,
        assets: RecapSlideAssets(heroPhoto: img, photos: {'x': img}),
      );
      final screen = _SpyCanvas();
      style.paintSlide(screen, const Size(390, 844));
      expect(screen.images, greaterThan(0)); // on screen: the hero shows
      for (final s in YearInTravelSlideStyle.slidesFor(_data)) {
        final spy = _SpyCanvas();
        YearInTravelSlideStyle(
          _data,
          s,
          assets: RecapSlideAssets(heroPhoto: img, photos: {'x': img}),
        ).paint(
          spy,
          const ShareCardData(visitedCodes: {}),
          ShareCardFormat.story,
        );
        expect(spy.images, 0, reason: '$s');
      }
    });

    testWidgets('Share: pick photos first; exported cards carry only those', (
      tester,
    ) async {
      final hero = await tester.runAsync(_image);
      List<YearInTravelSlideStyle>? exported;
      await tester.pumpWidget(
        _app(
          child: YearInTravelScreen(
            year: 2026,
            export: (slides, _) async {
              exported = slides;
              return ['x.png'];
            },
            send: (_, __, ___) async {},
          ),
          guess: false,
          photoIds: ['p0', 'p1', 'p2'],
          hero: hero,
        ),
      );
      await _pumps(tester, 3);
      await tester.tap(find.byKey(const Key('yit_share')));
      await _pumps(tester, 4);
      expect(find.byKey(const Key('recap_photo_picker')), findsOneWidget);
      await tester.tap(find.byKey(const Key('recap_photo_pick_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('recap_photo_share')));
      await _pumps(tester, 4);

      expect(exported, isNotNull);
      for (final s in exported!) {
        expect(s.assets.heroPhoto, isNull);
        expect(s.assets.photos.keys.toSet().difference({'p1'}), isEmpty);
      }
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YearInTravelScreen)),
      );
      final choices = c.read(recapChoicesProvider(2026)).valueOrNull!;
      expect(choices.pickedPhotoIds, ['p1']);
      expect(choices.shared, isTrue);
    });
  });
}
