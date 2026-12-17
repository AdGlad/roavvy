import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/journey/quokka_guide.dart';
import 'package:mobile_flutter/features/settings/journey_settings_tiles.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) => ProviderScope(
  child: MaterialApp(home: Scaffold(body: ListView(children: [child]))),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Journey guide switch hides and shows the Quokka (M337)', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const QuokkaGuideSwitch()));
    await tester.pump();
    final tile = find.byKey(const Key('settings-quokka-guide'));
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);

    await tester.tap(tile);
    await tester.pump();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(QuokkaGuideStore.kHiddenKey), isTrue);

    await tester.tap(tile);
    await tester.pump();
    expect(prefs.getBool(QuokkaGuideStore.kHiddenKey), isFalse);
  });
}
