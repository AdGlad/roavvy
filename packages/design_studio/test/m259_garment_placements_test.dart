import 'dart:convert';
import 'dart:io';

import 'package:design_studio/design_studio.dart';
import 'package:design_studio/garment_mockup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// M259 — each garment offers only the print areas Printful has.
void main() {
  // A garment that prints only on the front (none does today).
  const frontOnly = GarmentPlacements(
    areas: {PrintSide.front: Size(12, 16)},
    scales: {PrintSide.front: 1},
  );

  group('the enum matches the shared fixture', () {
    final fixture = jsonDecode(
      File(
        '../../apps/functions/src/assets/garment_placements.json',
      ).readAsStringSync(),
    ) as Map<String, dynamic>;
    final garments = fixture['garments'] as Map<String, dynamic>;

    test('every garment is in the fixture, and only those', () {
      expect(
        garments.keys.toSet(),
        GarmentKind.values.map((k) => k.name).toSet(),
      );
    });

    for (final kind in GarmentKind.values) {
      test('${kind.name}: faces, areas and label', () {
        final g = garments[kind.name] as Map<String, dynamic>;
        final faces = g['faces'] as Map<String, dynamic>;
        expect(
          kind.faces.map((f) => f.name).toSet(),
          faces.keys.toSet(),
        );
        for (final side in PrintSide.values) {
          final area = faces[side.name] as Map<String, dynamic>?;
          final printArea = kind.printArea(side);
          if (area == null) {
            expect(printArea, isNull);
            continue;
          }
          expect(
            printArea,
            Size(
              (area['width'] as num).toDouble(),
              (area['height'] as num).toDouble(),
            ),
          );
          expect(kind.placements.areas[side], printArea);
        }
        expect(kind.markLabel.printful, g['markLabel']);
        expect(g['labels'] as List, contains(g['markLabel']));
      });
    }
  });

  test('every garment offers every zone it can print (M267)', () {
    for (final kind in GarmentKind.values) {
      final p = kind.placements;
      // M267: the racerback's back print area starts ~9" below the collar,
      // so it has no collar (back neck) print.
      final noNeck = kind == GarmentKind.tank;
      expect(
          p.presets,
          [
            for (final pr in PrintLayoutPreset.values)
              if (!noNeck || pr.backZone != PrintZone.backNeck) pr,
          ],
          reason: kind.name);
      for (final side in PrintSide.values) {
        expect(
            p.zonesOn(side),
            [
              for (final z in PrintZone.on(side))
                if (!noNeck || z != PrintZone.backNeck) z,
            ],
            reason: kind.name);
      }
    }
  });

  test('a front-only garment: back zones and presets are filtered', () {
    expect(frontOnly.zonesOn(PrintSide.back), isEmpty);
    expect(frontOnly.zonesOn(PrintSide.front), PrintZone.on(PrintSide.front));
    expect(frontOnly.presets, [
      PrintLayoutPreset.front,
      PrintLayoutPreset.crest,
    ]);
    expect(frontOnly.allowsLayout(PrintLayout.standard), isFalse);
  });

  test('a zone too big for the face is hidden', () {
    // A 7"×8" face that doesn't scale the tee's zones.
    const small = GarmentPlacements(
      areas: {PrintSide.front: Size(7, 8), PrintSide.back: Size(7, 8)},
      scales: {PrintSide.front: 1, PrintSide.back: 1},
    );
    expect(small.allowsZone(PrintZone.fullFront), isFalse);
    expect(small.allowsZone(PrintZone.leftChest), isFalse); // ends at 11.75"
    expect(small.allowsZone(PrintZone.rightChest), isTrue);
    expect(small.allowsZone(PrintZone.backNeck), isFalse); // ends at 7.5"
    expect(small.zonesOn(PrintSide.front), [PrintZone.rightChest]);
  });

  test(
      'switching to a garment without the face falls back to the nearest '
      'preset, keeping the mark choice', () {
    final crestBack = PrintLayoutPreset.crestAndBack.layout.withBrandMark(
      false,
    );
    expect(frontOnly.fallback(crestBack),
        PrintLayoutPreset.crest.layout.withBrandMark(false));
    expect(frontOnly.fallback(PrintLayoutPreset.frontAndBack.layout),
        PrintLayoutPreset.front.layout);
    expect(frontOnly.fallback(PrintLayout.standard),
        PrintLayoutPreset.front.layout);
    // Allowed: unchanged.
    final crest = PrintLayoutPreset.crest.layout;
    expect(frontOnly.fallback(crest), same(crest));
    expect(GarmentKind.tank.placements.fallback(crestBack), same(crestBack));
  });

  test('the preview switch offers only the faces the garment has', () {
    expect(TeeView.offered(GarmentKind.tank.faces), TeeView.values);
    expect(TeeView.offered(frontOnly.faces), [TeeView.front]);
  });

  group('widgets', () {
    Future<void> pumpControls(
      WidgetTester t, {
      GarmentPlacements? placements,
      GarmentKind kind = GarmentKind.tee,
      PrintLayout layout = const PrintLayout(
        front: ZonePrint(PrintZone.fullFront),
      ),
    }) =>
        t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PrintLayoutControls(
                  layout: layout,
                  onChanged: (_) {},
                  kind: kind,
                  placements: placements,
                ),
              ),
            ),
          ),
        );

    testWidgets('controls hide back presets and zones on a front-only garment',
        (t) async {
      await pumpControls(t, placements: frontOnly);
      for (final p in PrintLayoutPreset.values) {
        expect(
          find.byKey(Key('layout-preset-${p.name}')),
          p.backZone == null ? findsOneWidget : findsNothing,
          reason: p.name,
        );
      }
      for (final z in PrintZone.on(PrintSide.back)) {
        expect(find.byKey(Key('layout-zone-back-${z.name}')), findsNothing);
      }
      expect(find.byKey(const Key('layout-zone-back-none')), findsNothing);
      expect(
        find.byKey(const Key('layout-zone-front-leftChest')),
        findsOneWidget,
      );
    });

    testWidgets('the tank keeps every preset and zone but the collar', (
      t,
    ) async {
      await pumpControls(t, kind: GarmentKind.tank);
      for (final p in PrintLayoutPreset.values) {
        expect(
          find.byKey(Key('layout-preset-${p.name}')),
          p == PrintLayoutPreset.frontAndNeck ? findsNothing : findsOneWidget,
        );
      }
      expect(
          find.byKey(const Key('layout-zone-back-fullBack')), findsOneWidget);
    });

    testWidgets('the preview switch hides Back on a front-only garment',
        (t) async {
      Future<void> pump(GarmentPlacements? p) => t.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: TeeViewSwitcher(
                  view: TeeView.front,
                  layout: PrintLayoutPreset.crest.layout,
                  onChanged: (_) {},
                  placements: p,
                ),
              ),
            ),
          );
      await pump(frontOnly);
      expect(find.byKey(const Key('tee-view-front')), findsOneWidget);
      expect(find.byKey(const Key('tee-view-back')), findsNothing);
      expect(find.byKey(const Key('tee-view-both')), findsNothing);
      await pump(null);
      expect(find.byKey(const Key('tee-view-back')), findsOneWidget);
      expect(find.byKey(const Key('tee-view-both')), findsOneWidget);
    });
  });
}
