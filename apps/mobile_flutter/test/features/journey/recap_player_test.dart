import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/journey/recap/recap_beat.dart';
import 'package:mobile_flutter/features/journey/recap/recap_player.dart';
import 'package:mobile_flutter/features/journey/recap/recap_script.dart';

const _s = Duration(seconds: 5);

Widget _host(List<RecapSlide> slides, {List<RecapSlideHandle>? handles}) =>
    MaterialApp(
      home: Scaffold(
        body: RecapPlayer(
          slides: slides,
          title: 'Test',
          onClose: () {},
          slideBuilder: (context, i, handle) {
            handles?.add(handle);
            return Text('slide $i');
          },
        ),
      ),
    );

void main() {
  group('RecapPlayer', () {
    testWidgets('an interactive slide waits (pulses) until answered', (
      tester,
    ) async {
      final handles = <RecapSlideHandle>[];
      await tester.pumpWidget(
        _host(const [
          RecapSlide(kind: RecapSlideKind.intro, duration: _s),
          RecapSlide(
            kind: RecapSlideKind.guess,
            duration: _s,
            waitsForInput: true,
          ),
          RecapSlide(kind: RecapSlideKind.map, duration: _s),
        ], handles: handles),
      );
      await tester.pump(const Duration(milliseconds: 5100));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('slide 1'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(handles.last.waitsForInput, isTrue);

      final opacities = <double>{};
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(seconds: 2));
        opacities.add(
          tester
              .widget<Opacity>(
                find.descendant(
                  of: find.byKey(const Key('yit_segment_fill_1')),
                  matching: find.byType(Opacity),
                ),
              )
              .opacity,
        );
      }
      expect(find.text('slide 1'), findsOneWidget);
      expect(opacities.length, greaterThan(1)); // pulsing

      handles.last.complete();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('slide 2'), findsOneWidget);
    });

    testWidgets('Skip moves on from an interactive slide', (tester) async {
      await tester.pumpWidget(
        _host(const [
          RecapSlide(
            kind: RecapSlideKind.guess,
            duration: _s,
            waitsForInput: true,
          ),
          RecapSlide(kind: RecapSlideKind.map, duration: _s),
        ]),
      );
      await tester.tap(find.text('Skip'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('slide 1'), findsOneWidget);
    });

    testWidgets('the last slide never closes itself; Done closes', (
      tester,
    ) async {
      var closed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecapPlayer(
              slides: const [
                RecapSlide(kind: RecapSlideKind.intro, duration: _s),
              ],
              title: 'Test',
              onClose: () => closed++,
              slideBuilder: (_, i, _) => Text('slide $i'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 5100));
      await tester.pump(const Duration(seconds: 20));
      expect(closed, 0);
      expect(find.text('slide 0'), findsOneWidget);
      // A tap on the right does not close it either.
      await tester.tapAt(
        tester.getRect(find.byKey(const Key('yit_slide_area'))).centerRight -
            const Offset(20, 0),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(closed, 0);
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(closed, 1);
    });

    testWidgets('beats hold while the slide is held', (tester) async {
      final ts = <double>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            recapBeatFeedbackProvider.overrideWithValue(
              RecapBeatFeedback(
                mode: CelebrationMode.off,
                haptics: (_) async {},
                playSound: (_) async {},
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: RecapPlayer(
                slides: const [
                  RecapSlide(kind: RecapSlideKind.route, duration: _s),
                  RecapSlide(kind: RecapSlideKind.map, duration: _s),
                ],
                title: 'Test',
                onClose: () {},
                slideBuilder:
                    (_, i, _) => RecapBeat(
                      kind: RecapBeatKind.draw,
                      builder: (_, t) {
                        ts.add(t);
                        return Text('slide $i');
                      },
                    ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final area = tester.getRect(find.byKey(const Key('yit_slide_area')));
      final g = await tester.startGesture(area.center);
      await tester.pump(const Duration(milliseconds: 50));
      final held = ts.last;
      expect(held, inExclusiveRange(0, 1));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(ts.last, closeTo(held, 0.02));
      await g.up();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(ts.last, greaterThan(held + 0.05));
    });
  });

  group('RecapBeatFeedback', () {
    RecapBeatFeedback fb(
      CelebrationMode m,
      List<RecapHaptic> h,
      List<String> s, {
      DateTime Function()? clock,
    }) => RecapBeatFeedback(
      mode: m,
      haptics: (x) async => h.add(x),
      playSound: (a) async => s.add(a),
      clock: clock,
    );

    test('Full / Calm / Off table', () {
      final full = fb(CelebrationMode.full, [], []);
      final calm = fb(CelebrationMode.calm, [], []);
      final off = fb(CelebrationMode.off, [], []);
      expect(full.hapticFor(RecapBeatEvent.countUpLands), RecapHaptic.light);
      expect(calm.hapticFor(RecapBeatEvent.countUpLands), RecapHaptic.light);
      expect(full.hapticFor(RecapBeatEvent.flagStamp), RecapHaptic.light);
      expect(calm.hapticFor(RecapBeatEvent.flagStamp), isNull);
      expect(full.hapticFor(RecapBeatEvent.newContinent), RecapHaptic.medium);
      expect(calm.hapticFor(RecapBeatEvent.guessReveal), RecapHaptic.light);
      expect(full.hapticFor(RecapBeatEvent.personaReveal), RecapHaptic.heavy);
      expect(calm.hapticFor(RecapBeatEvent.personaReveal), RecapHaptic.light);
      for (final e in RecapBeatEvent.values) {
        expect(off.hapticFor(e), isNull);
        expect(off.soundFor(e), isFalse);
        expect(calm.soundFor(e), isFalse);
        expect(full.soundFor(e), e == RecapBeatEvent.personaReveal);
      }
    });

    test('flag stamps are throttled to one per 120 ms', () {
      var now = DateTime(2026);
      final h = <RecapHaptic>[];
      final f = fb(CelebrationMode.full, h, [], clock: () => now);
      f.fire(RecapBeatEvent.flagStamp);
      now = now.add(const Duration(milliseconds: 50));
      f.fire(RecapBeatEvent.flagStamp);
      now = now.add(const Duration(milliseconds: 80));
      f.fire(RecapBeatEvent.flagStamp);
      expect(h, hasLength(2));
    });

    test('persona reveal in Full plays celebration.mp3', () {
      final s = <String>[];
      fb(CelebrationMode.full, [], s).fire(RecapBeatEvent.personaReveal);
      expect(s, ['audio/celebration.mp3']);
    });
  });

  group('RecapBeat', () {
    Widget beat(List<double> ts, List<RecapHaptic> h, {bool reduce = false}) =>
        ProviderScope(
          overrides: [
            recapBeatFeedbackProvider.overrideWithValue(
              RecapBeatFeedback(
                mode: CelebrationMode.full,
                haptics: (x) async => h.add(x),
                playSound: (_) async {},
              ),
            ),
          ],
          child: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: RecapBeat(
              kind: RecapBeatKind.countUp,
              event: RecapBeatEvent.countUpLands,
              builder: (_, t) {
                ts.add(t);
                return const SizedBox();
              },
            ),
          ),
        );

    testWidgets('counts up over 900 ms, then lands with a haptic', (
      tester,
    ) async {
      final ts = <double>[];
      final h = <RecapHaptic>[];
      await tester.pumpWidget(beat(ts, h));
      expect(ts.first, 0);
      await tester.pump(const Duration(milliseconds: 450));
      expect(ts.last, inExclusiveRange(0, 1));
      expect(h, isEmpty);
      await tester.pump(const Duration(milliseconds: 500));
      expect(ts.last, 1);
      expect(h, [RecapHaptic.light]);
      expect(recapCountAt(12, 0.5), 6);
      expect(recapCountAt(12, 1), 12);
    });

    testWidgets('Reduce Motion shows the final value at once', (tester) async {
      final ts = <double>[];
      final h = <RecapHaptic>[];
      await tester.pumpWidget(beat(ts, h, reduce: true));
      expect(ts, everyElement(1.0));
      await tester.pump();
      expect(h, [RecapHaptic.light]);
    });
  });
}
