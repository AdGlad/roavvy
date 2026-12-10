import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_forge_render/design_forge_render.dart';
import 'package:design_forge_render/src/clip/passport_stamp_fallback.dart';
import 'package:flutter_test/flutter_test.dart';

/// M261 — passport stamps: every trip an entry and an exit, one ink height
/// for every stamp (real or built-in), the original layout, no silent cap.

/// A white square flag for any code.
Future<String> _flag(String code) async =>
    '<svg xmlns="http://www.w3.org/2000/svg" width="30" height="20">'
    '<rect width="30" height="20" fill="#cc2244"/></svg>';

/// A PNG whose canvas is [cw]×[ch] with visible ink [iw]×[ih] at ([x], [y]):
/// padding differs per stamp, as in the real artwork.
Future<Uint8List> _png(int cw, int ch, ui.Rect ink, {bool round = false}) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  final p = ui.Paint()..color = const ui.Color(0xFF000000);
  if (round) {
    c.drawOval(ink, p);
  } else {
    c.drawRect(ink, p);
  }
  final img = await rec.endRecording().toImage(cw, ch);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

Future<double> _inkHeight(ui.Image img) async =>
    (await PassportLayout.alphaBounds(img))!.height;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('parseTrips', () {
    test('ZA→MZ→ZA: 6 stamps, 3 entry and 3 exit, in date order', () {
      final refs = PassportLayout.parseTrips(
          'za|01 MAR 24|05 MAR 24;mz|05 MAR 24|12 MAR 24;'
          'za|12 MAR 24|15 MAR 24',
          'entryExit');
      expect([for (final r in refs) r.slug], [
        'za_entry', 'za_exit', 'mz_entry', 'mz_exit', 'za_entry', 'za_exit', //
      ]);
      expect([for (final r in refs) r.date], [
        '01 MAR 24', '05 MAR 24', '05 MAR 24', '12 MAR 24', '12 MAR 24',
        '15 MAR 24', //
      ]);
    });

    test('a country with no trip gets one undated entry stamp', () {
      final refs = PassportLayout.parseTrips('za|01 MAR 24|05 MAR 24;sz||');
      expect([for (final r in refs) r.slug], ['za_entry', 'za_exit', 'sz_entry']);
      expect(refs.last.date, isNull);
    });
  });

  group('plan', () {
    List<PassportStampRef> trips(int n) => [
          for (var i = 0; i < n; i++) ...[
            PassportStampRef('za_entry', 'T$i'),
            PassportStampRef('za_exit', 'T$i'),
          ],
        ];

    test('a few trips keep every entry and exit, one size', () {
      final plan = PassportLayout.plan(trips(3), width: 1200, height: 1600);
      expect(plan.stamps, hasLength(6));
      expect(plan.reduced, isFalse);
      // The original radius 45·√(20/6), on a 1200-px short side.
      expect(plan.inkHeight,
          closeTo(2 * PassportLayout.radiusFor(6) * 1200 / 400, 0.01));
    });

    test('many trips force entry-only and flag it; no silent cap', () {
      final n = PassportLayout.maxLegibleStamps ~/ 2 + 10; // too many pairs
      final plan = PassportLayout.plan(trips(n), width: 1200, height: 1600);
      expect(plan.entryOnlyForced, isTrue);
      expect(plan.dropped, 0);
      expect(plan.stamps, hasLength(n));
      expect(plan.stamps.every((s) => s.slug.endsWith('_entry')), isTrue);
      // 30 trips: well within a legible page, nothing dropped.
      expect(PassportLayout.plan(trips(30), width: 1200, height: 1600).reduced,
          isFalse);
    });

    test('still too many: the latest stamps that fit, flagged', () {
      final n = PassportLayout.maxLegibleStamps + 7;
      final plan = PassportLayout.plan(trips(n), width: 1200, height: 1600);
      expect(plan.entryOnlyForced, isTrue);
      expect(plan.dropped, 7);
      expect(plan.stamps, hasLength(PassportLayout.maxLegibleStamps));
      expect(plan.stamps.last.date, 'T${n - 1}'); // newest kept
      expect(plan.stamps.first.date, 'T7'); // oldest dropped
    });

    test('deterministic per seed', () {
      final a = PassportLayout.plan(trips(4), width: 800, height: 800, seed: 9);
      final b = PassportLayout.plan(trips(4), width: 800, height: 800, seed: 9);
      expect([for (final s in a.slots) s.cx], [for (final s in b.slots) s.cx]);
    });
  });

  group('one size', () {
    testWidgets('a round and a wide stamp have the same ink height (2%)',
        (tester) async {
      await tester.runAsync(() async {
        // Round: small ink in a big padded canvas. Wide: 1.8:1, little padding.
        final pngs = {
          'aa_entry': await _png(600, 600, const ui.Rect.fromLTWH(200, 220, 180, 180),
              round: true),
          'bb_exit': await _png(400, 220, const ui.Rect.fromLTWH(20, 20, 360, 200)),
        };
        final resolver = SvgFlagResolver(_flag,
            passportStampLookup: (k) async =>
                pngs[k] ?? (throw StateError('missing $k')));
        const h = 240.0;
        final round = await resolver.passportStamp(
            const PassportStampRef('aa_entry'),
            inkHeight: h, maxWidth: 1000, ink: PassportInk.black);
        final wide = await resolver.passportStamp(
            const PassportStampRef('bb_exit'),
            inkHeight: h, maxWidth: 1000, ink: PassportInk.black);
        final missing = await resolver.passportStamp(
            const PassportStampRef('cc_entry', '01 JAN 24'),
            inkHeight: h, maxWidth: 1000, ink: PassportInk.black,
            fallback: true);
        final missingExit = await resolver.passportStamp(
            const PassportStampRef('cc_exit', '01 JAN 24'),
            inkHeight: h, maxWidth: 1000, ink: PassportInk.black,
            fallback: true);
        for (final img in [round!, wide!, missing!, missingExit!]) {
          expect(await _inkHeight(img), closeTo(h, h * 0.02));
        }
        // The wide stamp keeps its proportions.
        expect(wide.width / wide.height, closeTo(1.8, 0.05));
      });
    });

    testWidgets('a very wide stamp is limited by the cell width',
        (tester) async {
      await tester.runAsync(() async {
        final png = await _png(800, 100, const ui.Rect.fromLTWH(0, 0, 800, 100));
        final resolver = SvgFlagResolver(_flag,
            passportStampLookup: (k) async => png);
        final img = await resolver.passportStamp(
            const PassportStampRef('aa_entry'),
            inkHeight: 200, maxWidth: 400, ink: PassportInk.black);
        expect(img!.width, lessThanOrEqualTo(401));
      });
    });

    testWidgets('a missing PNG: the built-in stamp is the same size',
        (tester) async {
      await tester.runAsync(() async {
        const h = 180.0;
        final entry = await PassportStampFallback.single(
            const PassportStampRef('za_entry', '01 MAR 24'), h);
        final exit = await PassportStampFallback.single(
            const PassportStampRef('za_exit', '05 MAR 24'), h);
        expect(await _inkHeight(entry), closeTo(h, h * 0.02));
        expect(await _inkHeight(exit), closeTo(h, h * 0.02));
      });
    });

    testWidgets('the collage renders with real and missing stamps mixed',
        (tester) async {
      await tester.runAsync(() async {
        final png = await _png(300, 300, const ui.Rect.fromLTWH(50, 50, 200, 200),
            round: true);
        final resolver = SvgFlagResolver(_flag,
            passportStampLookup: (k) async =>
                k.startsWith('za') ? png : (throw StateError('missing')));
        final img = await resolver.resolvePassportCollage(
            PassportLayout.parseTrips(
                'za|01 MAR 24|05 MAR 24;mz|05 MAR 24|12 MAR 24;'
                'za|12 MAR 24|15 MAR 24'),
            width: 600,
            height: 800,
            seed: 3,
            ink: PassportInk.black);
        expect(img, isNotNull);
        expect(await PassportLayout.alphaBounds(img!), isNotNull);
      });
    });

    testWidgets("M263: a missing side uses the country's own other stamp",
        (tester) async {
      await tester.runAsync(() async {
        // A solid square: nothing like the built-in stamp's outline.
        final png = await _png(200, 200, const ui.Rect.fromLTWH(0, 0, 200, 200));
        final resolver = SvgFlagResolver(_flag,
            passportStampLookup: (k) async =>
                k == 'za_exit' || k == 'ie_entry'
                    ? png
                    : (throw StateError('missing')));
        for (final slug in ['za_entry', 'za_exit', 'ie_entry', 'ie_exit']) {
          final img = await resolver.passportStamp(PassportStampRef(slug),
              inkHeight: 100, ink: PassportInk.black);
          expect(img, isNotNull, reason: slug);
          expect(img!.width, 100, reason: slug);
        }
        // No artwork in either direction: the caller's built-in stamp.
        expect(
            await resolver.passportStamp(const PassportStampRef('hk_entry'),
                inkHeight: 100),
            isNull);
      });
    });
  });
}
