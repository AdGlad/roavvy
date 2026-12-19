import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/journey/journey_feedback.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/model/year_in_travel.dart';
import 'package:mobile_flutter/features/journey/recap/recap_beat.dart';
import 'package:mobile_flutter/features/journey/recap/recap_script.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_providers.dart';
import 'package:mobile_flutter/features/journey/year_in_travel_screen.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/share_card/share_card_data.dart';
import 'package:mobile_flutter/features/share_card/year_in_travel_style.dart';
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
];

/// Slides in the default 2026 story.
final _n = RecapScript.build(YearInTravelData.build(_trips, 2026)).length;

CelebrationModeNotifier _mode(CelebrationMode m) => CelebrationModeNotifier(
  CelebrationModeStore(prefs: () async => throw StateError('no prefs')),
)..set(m);

Widget _app({
  required Widget child,
  List<TripRecord>? trips,
  bool phase3 = true,
  DateTime? now,
  CelebrationMode mode = CelebrationMode.full,
  List<RecapHaptic>? haptics,
  List<String>? sounds,
  MediaQueryData? media,
  bool recapV2 = true,
}) {
  Widget app = ProviderScope(
    overrides: [
      journeyFlagsProvider.overrideWithValue(
        JourneyFlags(phase1: true, phase2: true, phase3: phase3),
      ),
      tripListProvider.overrideWith((ref) async => trips ?? _trips),
      journeyTripUnitGapDaysProvider.overrideWithValue(3),
      yearRecapV2Provider.overrideWithValue(recapV2),
      recapTimingProvider.overrideWithValue(const RecapTiming()),
      // The guess experiment (M349) is covered in recap_interactions_test.
      recapGuessEnabledProvider.overrideWithValue(false),
      recapWorldMapProvider.overrideWithValue(null),
      recapFlagAssetsProvider.overrideWith(
        (ref, year) async => RecapSlideAssets.none,
      ),
      recapHeroPhotoProvider.overrideWith((ref, year) async => null),
      yearInTravelClockProvider.overrideWithValue(
        () => now ?? DateTime(2026, 12, 17),
      ),
      celebrationModeProvider.overrideWith((ref) => _mode(mode)),
      recapHapticsProvider.overrideWithValue((h) async => haptics?.add(h)),
      journeySoundPlayerProvider.overrideWithValue(
        (asset) async => sounds?.add(asset),
      ),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );
  if (media != null) app = MediaQuery(data: media, child: app);
  return app;
}

/// Lets the data load and the first slide appear (well under one slide).
Future<void> _load(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Pumps past a slide change.
Future<void> _step(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 200));
}

double _fill(WidgetTester tester, int i) =>
    tester
        .widget<FractionallySizedBox>(find.byKey(Key('yit_segment_fill_$i')))
        .widthFactor!;

/// Pumps [d] of fake time in 100 ms frames, so tickers see it pass.
Future<void> _wait(WidgetTester tester, Duration d) async {
  for (var ms = 0; ms < d.inMilliseconds; ms += 100) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _slide(int n, [String rest = '']) =>
    find.bySemanticsLabel(RegExp('Slide $n of \\d+:$rest'));

void main() {
  group('YearInTravelScreen', () {
    testWidgets('tap zones and Next move through every slide', (tester) async {
      await tester.pumpWidget(
        _app(child: const YearInTravelScreen(year: 2026)),
      );
      await _load(tester);

      expect(_n, greaterThanOrEqualTo(7));
      expect(find.byKey(Key('yit_segment_${_n - 1}')), findsOneWidget);
      expect(find.byKey(Key('yit_segment_$_n')), findsNothing);
      expect(_slide(1, ' Your year'), findsOneWidget);
      expect(_fill(tester, 1), 0);

      // Tap the right of the slide: next.
      final area = tester.getRect(find.byKey(const Key('yit_slide_area')));
      await tester.tapAt(Offset(area.right - 20, area.center.dy));
      await _step(tester);
      expect(_fill(tester, 0), 1);
      expect(_slide(2), findsOneWidget);

      // Tap the left: back.
      await tester.tapAt(Offset(area.left + 20, area.center.dy));
      await _step(tester);
      expect(_slide(1), findsOneWidget);

      for (var i = 0; i < _n - 2; i++) {
        await tester.tap(find.byKey(const Key('yit_next')));
        await _step(tester);
      }
      // M351 Next, then the M350 Share slide ends the story.
      expect(_slide(_n - 1, ' Next year'), findsOneWidget);
      await tester.tap(find.byKey(const Key('yit_next')));
      await _step(tester);
      expect(_slide(_n, ' Share your year'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('auto-advances after recap_slide_ms; the segment fills', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(child: const YearInTravelScreen(year: 2026)),
      );
      await _load(tester);
      await tester.pump(const Duration(milliseconds: 2300));
      expect(_fill(tester, 0), closeTo(0.5, 0.06));
      expect(_slide(1), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2600));
      await _step(tester);
      expect(_slide(2), findsOneWidget);
      expect(_fill(tester, 0), 1);
    });

    testWidgets('holding pauses; letting go resumes without skipping', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(child: const YearInTravelScreen(year: 2026)),
      );
      await _load(tester);
      final area = tester.getRect(find.byKey(const Key('yit_slide_area')));
      final g = await tester.startGesture(area.center);
      await _wait(tester, const Duration(seconds: 8));
      expect(_slide(1), findsOneWidget);
      final held = _fill(tester, 0);
      expect(held, lessThan(0.1));
      await g.up();
      await _step(tester);
      expect(_slide(1), findsOneWidget);
      await _wait(tester, const Duration(seconds: 5));
      await _step(tester);
      expect(_slide(2), findsOneWidget);
    });

    testWidgets('pauses while the app is in the background', (tester) async {
      await tester.pumpWidget(
        _app(child: const YearInTravelScreen(year: 2026)),
      );
      await _load(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await _wait(tester, const Duration(seconds: 8));
      expect(_slide(1), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _wait(tester, const Duration(seconds: 5));
      await _step(tester);
      expect(_slide(2), findsOneWidget);
    });

    testWidgets('swipe down closes', (tester) async {
      await tester.pumpWidget(
        _app(
          child: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const YearInTravelScreen(year: 2026),
                        ),
                      ),
                  child: const Text('open'),
                ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await _load(tester);
      await _step(tester);
      expect(find.byType(YearInTravelScreen), findsOneWidget);
      await tester.fling(
        find.byKey(const Key('yit_slide_area')),
        const Offset(0, 300),
        1500,
      );
      await _step(tester);
      await _step(tester);
      expect(find.byType(YearInTravelScreen), findsNothing);
    });

    testWidgets('VoiceOver: no auto-advance; Back and Next are buttons', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          media: const MediaQueryData(accessibleNavigation: true),
          child: const YearInTravelScreen(year: 2026),
        ),
      );
      await _load(tester);
      await _wait(tester, const Duration(seconds: 20));
      expect(_slide(1), findsOneWidget);
      expect(find.byKey(const Key('yit_back')), findsOneWidget);
      expect(find.bySemanticsLabel('Previous slide'), findsOneWidget);
      // The slide reads its fact as one sentence.
      expect(
        find.bySemanticsLabel(
          RegExp('Your year\\. 1 country in 2026 so far\\.'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('yit_next')));
      await _step(tester);
      expect(_slide(2), findsOneWidget);
      await tester.tap(find.byKey(const Key('yit_back')));
      await _step(tester);
      expect(_slide(1), findsOneWidget);
    });

    testWidgets('count-up runs, and Reduce Motion shows final values', (
      tester,
    ) async {
      double paintT() =>
          (tester
                      .widget<CustomPaint>(
                        find.byKey(const Key('yit_slide_paint')),
                      )
                      .painter!
                  as RecapSlidePainter)
              .t;

      await tester.pumpWidget(
        _app(child: const YearInTravelScreen(year: 2026)),
      );
      await _load(tester);
      expect(paintT(), lessThan(1));
      await _wait(tester, const Duration(seconds: 1));
      expect(paintT(), 1);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        _app(
          media: const MediaQueryData(disableAnimations: true),
          child: const YearInTravelScreen(year: 2026),
        ),
      );
      await _load(tester);
      expect(paintT(), 1);
      await tester.tap(find.byKey(const Key('yit_next')));
      await tester.pump();
      // The slide's switcher (the header's year chips have their own).
      final switcher = tester.widget<AnimatedSwitcher>(
        find
            .descendant(
              of: find.byKey(const Key('yit_slide_area')),
              matching: find.byType(AnimatedSwitcher),
            )
            .first,
      );
      expect(switcher.duration, const Duration(milliseconds: 200));
      await _step(tester);
      expect(_slide(2), findsOneWidget);
      expect(paintT(), 1);
    });

    Future<void> toPersona(WidgetTester tester) async {
      for (var i = 0; i < _n - 2; i++) {
        await tester.tap(find.byKey(const Key('yit_next')));
        await _step(tester);
      }
      await tester.pump(const Duration(milliseconds: 1500));
    }

    testWidgets('Full: persona reveal fires heavy haptic and the sound', (
      tester,
    ) async {
      final haptics = <RecapHaptic>[];
      final sounds = <String>[];
      await tester.pumpWidget(
        _app(
          haptics: haptics,
          sounds: sounds,
          child: const YearInTravelScreen(year: 2026),
        ),
      );
      await _load(tester);
      await toPersona(tester);
      expect(haptics.last, RecapHaptic.heavy);
      expect(sounds, [kRecapRevealSound]);
    });

    testWidgets('Off: no haptics and no sound', (tester) async {
      final haptics = <RecapHaptic>[];
      final sounds = <String>[];
      final channel = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') channel.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        _app(
          mode: CelebrationMode.off,
          haptics: haptics,
          sounds: sounds,
          child: const YearInTravelScreen(year: 2026),
        ),
      );
      await _load(tester);
      await _wait(tester, const Duration(seconds: 1));
      await toPersona(tester);
      expect(haptics, isEmpty);
      expect(sounds, isEmpty);
      expect(channel, isEmpty);
    });

    testWidgets('Share sends the current slide; Share all sends every slide', (
      tester,
    ) async {
      final exported = <List<String>>[];
      final sent = <List<String>>[];
      await tester.pumpWidget(
        _app(
          child: YearInTravelScreen(
            year: 2026,
            export: (slides, ShareCardData mapData) async {
              final ids = [for (final s in slides) s.id];
              exported.add(ids);
              return [for (final id in ids) '/tmp/$id.png'];
            },
            send: (paths, text, origin) async {
              sent.add(paths);
              expect(text, contains('2026'));
            },
          ),
        ),
      );
      await _load(tester);

      await tester.tap(find.byKey(const Key('yit_share')));
      await _step(tester);
      expect(exported.single, ['year_2026_intro']);
      expect(sent.single, ['/tmp/year_2026_intro.png']);

      await tester.tap(find.byKey(const Key('yit_next')));
      await _step(tester);
      await tester.tap(find.byKey(const Key('yit_share')));
      await _step(tester);
      expect(exported.last, ['year_2026_firstVisits']);

      await tester.tap(find.byKey(const Key('yit_share_all')));
      await _step(tester);
      // Every card: all slides but the M350 share slide.
      expect(sent.last, hasLength(_n - 1));
      expect(exported.last.toSet(), hasLength(_n - 1));
    });

    testWidgets('a home year gets four kind slides and Share', (tester) async {
      await tester.pumpWidget(
        _app(
          trips: [_trip('a', 'FR', DateTime(2024, 5, 1), 3)],
          child: const YearInTravelScreen(year: 2026),
        ),
      );
      await _load(tester);
      expect(find.byKey(const Key('yit_segment_4')), findsOneWidget);
      expect(find.byKey(const Key('yit_segment_5')), findsNothing);
    });
  });

  group('YearInTravelEntryCard', () {
    testWidgets('shows in December with the flag on and opens the story', (
      tester,
    ) async {
      await tester.pumpWidget(_app(child: const YearInTravelEntryCard()));
      await tester.pumpAndSettle();
      // M351: December says "so far" with year_recap_v2 on.
      expect(find.text('Your 2026 in Travel… so far'), findsOneWidget);
      await tester.tap(find.byKey(const Key('year_in_travel_entry')));
      await _load(tester);
      await _step(tester);
      expect(find.byType(YearInTravelScreen), findsOneWidget);
    });

    testWidgets('December without year_recap_v2 keeps the M339 title', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(recapV2: false, child: const YearInTravelEntryCard()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your 2026 in travel'), findsOneWidget);
    });

    testWidgets('January recaps last year', (tester) async {
      await tester.pumpWidget(
        _app(now: DateTime(2027, 1, 20), child: const YearInTravelEntryCard()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your 2026 in travel'), findsOneWidget);
    });

    testWidgets('hidden outside Dec–Jan', (tester) async {
      await tester.pumpWidget(
        _app(now: DateTime(2026, 6, 1), child: const YearInTravelEntryCard()),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('year_in_travel_entry')), findsNothing);
    });

    testWidgets('hidden with journey_v2_phase3 off', (tester) async {
      await tester.pumpWidget(
        _app(phase3: false, child: const YearInTravelEntryCard()),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('year_in_travel_entry')), findsNothing);
    });
  });
}
