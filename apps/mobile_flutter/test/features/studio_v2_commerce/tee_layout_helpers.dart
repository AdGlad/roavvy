// M266: the tee page sets where each side prints (Front design / Back
// design, then a spot). These set a whole layout the way a traveller would.

import 'package:design_studio/design_studio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _tap(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key), skipOffstage: false);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Chooses [side]'s design (Front design / Back design).
Future<void> chooseTeeSide(WidgetTester tester, PrintSide side) =>
    _tap(tester, 'tee-design-side-${side.name}');

/// Sets the page to [p]'s spots: the sides that print first, then clears
/// the rest, and ends on the back's design when the back prints (where the
/// page opens), else the front's.
Future<void> setTeeLayout(WidgetTester tester, PrintLayoutPreset p) async {
  final want = {PrintSide.front: p.frontZone, PrintSide.back: p.backZone};
  for (final MapEntry(key: side, value: zone) in want.entries) {
    if (zone == null) continue;
    await chooseTeeSide(tester, side);
    await _tap(tester, 'layout-zone-${side.name}-${zone.name}');
  }
  for (final MapEntry(key: side, value: zone) in want.entries) {
    if (zone != null) continue;
    await chooseTeeSide(tester, side);
    await _tap(tester, 'layout-zone-${side.name}-none');
  }
  await chooseTeeSide(
    tester,
    p.backZone != null ? PrintSide.back : PrintSide.front,
  );
}
