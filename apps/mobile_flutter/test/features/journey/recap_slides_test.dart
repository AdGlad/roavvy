// M348: the recap slide set and graphic system.
//
// No golden files (apps/mobile_flutter/CLAUDE.md): every slide is painted at
// the 1080×1920 share size and driven on screen at 390×844 for each edge
// case, and the graphic tokens are checked for contrast.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/journey/journey_feedback.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel.dart';
import 'package:mobile_flutter/features/journey/recap/recap_beat.dart';
import 'package:mobile_flutter/features/journey/recap/recap_script.dart';
import 'package:mobile_flutter/features/journey/recap/recap_theme.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/share_card/share_card_style.dart';
import 'package:mobile_flutter/features/share_card/year_in_travel_style.dart';
import 'package:shared_models/shared_models.dart';

TripRecord _trip(
  String id,
  String cc,
  DateTime start,
  int nights, {
  int photos = 3,
  double? lat,
  double? lng,
}) => TripRecord(
  id: id,
  countryCode: cc,
  startedOn: start,
  endedOn: DateTime(start.year, start.month, start.day + nights),
  photoCount: photos,
  isManual: false,
  firstLat: lat,
  firstLng: lng,
  lastLat: lat,
  lastLng: lng,
);

/// The edge cases the acceptance criteria name.
final Map<String, List<TripRecord>> _cases = {
  'typical': [
    _trip('p', 'FR', DateTime(2025, 5, 1), 3),
    _trip('a', 'FR', DateTime(2026, 2, 1), 2, lat: 48.8, lng: 2.3),
    _trip('b', 'IT', DateTime(2026, 4, 1), 9, lat: 41.9, lng: 12.5),
    _trip('c', 'JP', DateTime(2026, 9, 1), 5, lat: 35.7, lng: 139.7),
    _trip('d', 'KE', DateTime(2026, 11, 1), 6, lat: -1.3, lng: 36.8),
  ],
  'long names': [
    _trip('p', 'FR', DateTime(2025, 5, 1), 3),
    _trip('a', 'BA', DateTime(2026, 3, 1), 4),
    _trip('b', 'VC', DateTime(2026, 5, 1), 4),
    _trip('c', 'CD', DateTime(2026, 7, 1), 12),
  ],
  'one country': [_trip('a', 'ES', DateTime(2026, 4, 1), 21)],
  'forty countries': [
    for (final (i, cc) in _forty.indexed)
      _trip('t$i', cc, DateTime(2026, 1 + i ~/ 4, 1 + (i % 4) * 7), 2),
  ],
  'no photos': [
    _trip('p', 'FR', DateTime(2024, 5, 1), 3, photos: 0),
    _trip('a', 'PT', DateTime(2026, 6, 1), 4, photos: 0),
    _trip('b', 'PT', DateTime(2026, 8, 1), 2, photos: 0),
  ],
  'home year': [_trip('a', 'FR', DateTime(2024, 5, 1), 3)],
  'empty account': const [],
};

const _forty = [
  'FR', 'DE', 'IT', 'ES', 'PT', 'NL', 'BE', 'CH', 'AT', 'GR', //
  'SE', 'NO', 'DK', 'FI', 'PL', 'CZ', 'HU', 'HR', 'SI', 'IE',
  'GB', 'IS', 'US', 'CA', 'MX', 'BR', 'AR', 'CL', 'PE', 'JP',
  'KR', 'TH', 'VN', 'IN', 'AU', 'NZ', 'ZA', 'KE', 'EG', 'MA',
];

YearInTravelData _data(String name) =>
    YearInTravelData.build(_cases[name]!, 2026);

Future<ui.Image> _image(int w, int h, Color c) {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = c,
  );
  return rec.endRecording().toImage(w, h);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('graphic system', () {
    test('all text is at least 4.5:1 on its ground or photo scrim', () {
      for (final (name, fg, bg) in recapTextPairs()) {
        expect(
          contrastRatio(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$name: ${contrastRatio(fg, bg).toStringAsFixed(2)}',
        );
      }
    });

    test('contrast helper matches WCAG reference values', () {
      expect(
        contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
        closeTo(21, 0.01),
      );
      expect(
        contrastRatio(const Color(0xFF777777), const Color(0xFFFFFFFF)),
        closeTo(4.48, 0.02),
      );
      expect(
        contrastRatio(RecapColors.white, RecapColors.recordsTeal),
        lessThan(4.5),
      );
    });

    test('type scale follows the plan', () {
      expect(RecapType.heroMin, 64);
      expect(RecapType.heroMax, 96);
      expect(RecapType.personaName, 32);
      expect(RecapType.label, 13);
      expect(RecapType.min, 12);
      expect(RecapType.flagCircle, 44);
      expect(RecapType.flagRim, 3);
    });

    test('every persona has its own ground', () {
      final grounds = {
        for (final p in TravellerPersona.values) RecapColors.persona(p),
      };
      expect(grounds, hasLength(TravellerPersona.values.length));
    });
  });

  group('RecapStamp', () {
    test('at most 12 circles, the last "+N"', () {
      expect(RecapStamp.circles(5), 5);
      expect(RecapStamp.flagsShown(5), 5);
      expect(RecapStamp.circles(12), 12);
      expect(RecapStamp.flagsShown(12), 12);
      expect(RecapStamp.circles(40), 12);
      expect(RecapStamp.flagsShown(40), 11);
    });

    test('120 ms stagger; marks land in order; t = 1 is final', () {
      expect(RecapStamp.totalMs(1), 360);
      expect(RecapStamp.totalMs(3), 600);
      expect(RecapStamp.totalMs(3, callout: true), 1100);
      final marks = RecapStamp.marks(40);
      expect(marks, hasLength(12));
      expect(marks.last, 1.0);
      for (var i = 1; i < marks.length; i++) {
        expect(marks[i], greaterThan(marks[i - 1]));
      }
      expect(RecapStamp.progressOf(0, 3, 0), 0);
      expect(RecapStamp.progressOf(2, 3, 0.1), 0);
      expect(RecapStamp.progressOf(2, 3, 1), 1);
      expect(RecapStamp.calloutOf(3, 0.5), 0);
      expect(RecapStamp.calloutOf(3, 1), 1);
    });
  });

  group('copy helpers', () {
    test('compare chips: none without a previous year', () {
      final d = _data('one country');
      expect(d.previous, isNull);
      expect(recapCompareChips(d), isEmpty);
    });

    test('compare chips: gains and first continents only', () {
      final d = _data('typical');
      final chips = recapCompareChips(d);
      expect(chips, contains('+3 countries'));
      expect(chips, contains('First time in Africa'));
      expect(chips.where((c) => c.startsWith('-')), isEmpty);
    });

    test('thousands', () {
      expect(recapThousands(20000), '20,000');
      expect(recapThousands(999), '999');
      expect(recapThousands(1234567), '1,234,567');
    });

    test('route stops are in date order with geotags or centroids', () {
      final d = _data('typical');
      expect(
        [for (final s in d.routeStops) s.countryCode],
        ['FR', 'IT', 'JP', 'KE'],
      );
      expect(d.routeStops.every((s) => s.located), isTrue);
      final l = _data('long names');
      expect(l.routeStops.any((s) => s.located), isFalse);
    });

    test('biggest trip unit carries its trip ids', () {
      expect(_data('one country').biggestTrip!.tripIds, ['a']);
    });
  });

  group('share export at 1080×1920', () {
    for (final name in _cases.keys) {
      test('every slide paints: $name', () async {
        final d = _data(name);
        final flag = await _image(160, 120, const Color(0xFF3366CC));
        final photo = await _image(300, 400, const Color(0xFFFFFFFF));
        final assets = RecapSlideAssets(
          flags: {for (final c in d.countryCodes) c: flag},
          flagColours: {
            if (d.biggestTrip != null)
              d.biggestTrip!.countryCodes.first: const [
                Color(0xFFAA151B),
                Color(0xFFF1BF00),
              ],
          },
          heroPhoto: photo,
        );
        final kinds = YearInTravelSlideStyle.slidesFor(d);
        expect(kinds, isNotEmpty);
        for (final k in kinds) {
          for (final a in [RecapSlideAssets.none, assets]) {
            for (final soFar in [false, true]) {
              final style = YearInTravelSlideStyle(
                d,
                k,
                assets: a,
                soFar: soFar,
              );
              final rec = ui.PictureRecorder();
              style.paint(
                ui.Canvas(rec),
                YearInTravelSlideStyle.yearMapData(d),
                ShareCardFormat.story,
              );
              final img = await rec.endRecording().toImage(1080, 1920);
              expect(img.width, 1080);
              img.dispose();
            }
          }
          // Mid-beat frames on screen size too.
          for (final t in [0.0, 0.3, 0.7]) {
            final rec = ui.PictureRecorder();
            YearInTravelSlideStyle(
              d,
              k,
              assets: assets,
            ).paintSlide(ui.Canvas(rec), const Size(390, 640), t: t);
            rec.endRecording().dispose();
          }
        }
      });
    }

    test('home year: intro, places, persona (The Dreamer), next', () {
      final d = _data('home year');
      expect(YearInTravelSlideStyle.slidesFor(d), [
        YearSlideKind.intro,
        YearSlideKind.map,
        YearSlideKind.persona,
        YearSlideKind.nextYear,
      ]);
      expect(d.persona.title, 'The Dreamer');
    });

    test('chapters: each slide sits on its own ground', () {
      final d = _data('typical');
      expect(
        YearInTravelSlideStyle(d, YearSlideKind.intro).ground.bottom,
        RecapColors.navy,
      );
      expect(
        YearInTravelSlideStyle(d, YearSlideKind.firstVisits).ground.bottom,
        RecapColors.teal,
      );
      expect(
        YearInTravelSlideStyle(d, YearSlideKind.route).ground.bottom,
        RecapColors.ocean,
      );
      expect(
        YearInTravelSlideStyle(d, YearSlideKind.numbers).ground.bottom,
        RecapColors.numbersTeal,
      );
      expect(
        YearInTravelSlideStyle(d, YearSlideKind.persona).ground.bottom,
        RecapColors.persona(d.persona),
      );
    });
  });

  group('on screen at 390×844', () {
    Widget app(
      List<TripRecord> trips, {
      DateTime? now,
      List<RecapHaptic>? haptics,
      MediaQueryData? media,
    }) {
      Widget w = ProviderScope(
        overrides: [
          journeyFlagsProvider.overrideWithValue(
            JourneyFlags(phase1: true, phase2: true, phase3: true),
          ),
          tripListProvider.overrideWith((ref) async => trips),
          journeyTripUnitGapDaysProvider.overrideWithValue(3),
          recapTimingProvider.overrideWithValue(const RecapTiming()),
          // The guess experiment (M349) is covered in recap_interactions_test.
          recapGuessEnabledProvider.overrideWithValue(false),
          recapWorldMapProvider.overrideWithValue(null),
          recapFlagAssetsProvider.overrideWith(
            (ref, year) async => RecapSlideAssets.none,
          ),
          recapHeroPhotoProvider.overrideWith((ref, year) async => null),
          yearInTravelClockProvider.overrideWithValue(
            () => now ?? DateTime(2027, 1, 10),
          ),
          celebrationModeProvider.overrideWith(
            (ref) => CelebrationModeNotifier(
              CelebrationModeStore(
                prefs: () async => throw StateError('no prefs'),
              ),
            )..set(CelebrationMode.full),
          ),
          recapHapticsProvider.overrideWithValue((h) async => haptics?.add(h)),
          journeySoundPlayerProvider.overrideWithValue((_) async {}),
        ],
        child: const MaterialApp(home: YearInTravelScreen(year: 2026)),
      );
      if (media != null) w = MediaQuery(data: media, child: w);
      return w;
    }

    Future<void> pumpFor(WidgetTester tester, int ms) async {
      for (var i = 0; i < ms; i += 100) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    void phone(WidgetTester tester) {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
    }

    for (final name in _cases.keys.where((n) => n != 'empty account')) {
      testWidgets('every slide shows: $name', (tester) async {
        phone(tester);
        final d = _data(name);
        // The played script: painted slides plus M349's interactive ones.
        final script = RecapScript.build(d);
        await tester.pumpWidget(app(_cases[name]!));
        await pumpFor(tester, 300);
        // Every slide before the final Share slide (M350).
        for (var i = 0; i < script.length - 1; i++) {
          final painted = yearSlideKindOf(script[i].kind);
          if (painted == null) {
            // Interactive slide (M349): skipped in one tap.
            expect(find.text('Skip'), findsOneWidget);
            await tester.tap(find.byKey(const Key('yit_next')));
            await pumpFor(tester, 400);
            continue;
          }
          final style = YearInTravelSlideStyle(d, painted);
          expect(
            find.bySemanticsLabel(
              RegExp(
                'Slide ${i + 1} of ${script.length}: ${RegExp.escape(style.label)}',
              ),
            ),
            findsOneWidget,
            reason: '$name slide ${i + 1}',
          );
          // The M351 Next slide is interactive widgets, not a painting.
          final paint = tester.getSize(
            find.byKey(
              script[i].kind == RecapSlideKind.next
                  ? const Key('recap_next_slide')
                  : const Key('yit_slide_paint'),
            ),
          );
          expect(paint.width, 390);
          await pumpFor(tester, 2600); // through every beat
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const Key('yit_next')));
          await pumpFor(tester, 400);
        }
        // Then the M350 Share slide, which fits the phone too.
        expect(find.byKey(const Key('recap_share_slide')), findsOneWidget);
        expect(tester.takeException(), isNull);
        // The last slide waits: well past its time it is still there.
        await pumpFor(tester, 8000);
        expect(find.text('Done'), findsOneWidget);
        expect(find.byType(YearInTravelScreen), findsOneWidget);
      });
    }

    testWidgets('forty countries: the slide reads every new country', (
      tester,
    ) async {
      phone(tester);
      await tester.pumpWidget(app(_cases['forty countries']!));
      await pumpFor(tester, 300);
      await tester.tap(find.byKey(const Key('yit_next')));
      await pumpFor(tester, 400);
      expect(
        find.bySemanticsLabel(RegExp('40 countries, 40 for the first time')),
        findsOneWidget,
      );
    });

    testWidgets('December: the intro says "so far"', (tester) async {
      phone(tester);
      await tester.pumpWidget(
        app(_cases['typical']!, now: DateTime(2026, 12, 5)),
      );
      await pumpFor(tester, 300);
      expect(
        find.bySemanticsLabel(RegExp('4 countries in 2026 so far\\.')),
        findsOneWidget,
      );
    });

    testWidgets('flags stamp with light haptics; new continent lands medium', (
      tester,
    ) async {
      phone(tester);
      final haptics = <RecapHaptic>[];
      await tester.pumpWidget(app(_cases['typical']!, haptics: haptics));
      await pumpFor(tester, 1200);
      haptics.clear();
      await tester.tap(find.byKey(const Key('yit_next')));
      await pumpFor(tester, 2000);
      expect(haptics, contains(RecapHaptic.light));
      expect(haptics.last, RecapHaptic.medium);
    });

    testWidgets('Reduce Motion: flags appear together, one stamp haptic', (
      tester,
    ) async {
      phone(tester);
      final haptics = <RecapHaptic>[];
      await tester.pumpWidget(
        app(
          _cases['typical']!,
          haptics: haptics,
          media: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
        ),
      );
      await pumpFor(tester, 300);
      haptics.clear();
      await tester.tap(find.byKey(const Key('yit_next')));
      await tester.pump(const Duration(milliseconds: 50));
      final painter =
          tester
                  .widget<CustomPaint>(
                    find.byKey(const Key('yit_slide_paint')).last,
                  )
                  .painter!
              as RecapSlidePainter;
      expect(painter.style.kind, YearSlideKind.firstVisits);
      // Already final on the first frame of the slide.
      expect(painter.t, 1);
      await pumpFor(tester, 300);
      expect(haptics, [RecapHaptic.light, RecapHaptic.medium]);
    });
  });
}
