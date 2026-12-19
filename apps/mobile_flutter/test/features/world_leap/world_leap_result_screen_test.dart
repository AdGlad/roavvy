// M361 — World Leap result: kind copy, image share, next step (ux_v3_habit);
// unchanged with the flag off.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/app_tab.dart';
import 'package:mobile_flutter/core/notification_service.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/features/journey/side_quests.dart';
import 'package:mobile_flutter/features/play/game_next_step.dart';
import 'package:mobile_flutter/features/world_leap/domain/models/world_leap_failure_reason.dart';
import 'package:mobile_flutter/features/world_leap/domain/models/world_leap_launch.dart';
import 'package:mobile_flutter/features/world_leap/domain/models/world_leap_run.dart';
import 'package:mobile_flutter/features/world_leap/domain/models/world_leap_score_breakdown.dart';
import 'package:mobile_flutter/features/world_leap/presentation/screens/world_leap_result_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

WorldLeapLaunch _launch(int n) => WorldLeapLaunch(
  launchNumber: n,
  fromCountryCode: 'AU',
  fromCountryName: 'Australia',
  toCountryCode: 'NZ',
  toCountryName: 'New Zealand',
  bearing: 90,
  power: 0.6,
  distanceKm: 2000,
  landingLat: -41,
  landingLon: 174,
  scoreBreakdown: WorldLeapScoreBreakdown.zero(),
  timestamp: DateTime(2026, 12, 19),
);

final _run = WorldLeapRun(
  id: 'r1',
  userId: 'u',
  date: '2026-12-19',
  startCountryCode: 'AU',
  startCountryName: 'Australia',
  launches: [for (var i = 1; i <= 7; i++) _launch(i)],
  totalScore: 900,
  failureReason: WorldLeapFailureReason.water,
);

Widget _app({required UxV3Flags flags, bool pushed = false}) {
  final screen = WorldLeapResultScreen(
    run: _run,
    onPlayAgain: () {},
    onDone: () {},
  );
  return ProviderScope(
    overrides: [
      uxV3FlagsProvider.overrideWithValue(flags),
      worldLeapWeekBestProvider.overrideWith((_) async => 900),
    ],
    child: MaterialApp(
      home:
          pushed
              ? Builder(
                builder:
                    (context) => Scaffold(
                      body: TextButton(
                        onPressed:
                            () => Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) => screen),
                            ),
                        child: const Text('home'),
                      ),
                    ),
              )
              : screen,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'world_leap_best_score': 5000});
    NotificationService.instance.pendingTab.value = null;
  });

  Future<void> setSize(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets('flag off: blunt header, Share / Play Again / Done unchanged', (
    tester,
  ) async {
    await setSize(tester);
    await tester.pumpWidget(_app(flags: UxV3Flags.off));
    await tester.pumpAndSettle();
    expect(find.text('Landed in the ocean!'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Play Again'), findsOneWidget);
    expect(find.text(kBackToQuestsLabel), findsNothing);
  });

  testWidgets('flag on: kind line with the week best', (tester) async {
    await setSize(tester);
    await tester.pumpWidget(_app(flags: const UxV3Flags(habit: true)));
    await tester.pumpAndSettle();
    expect(find.text('Splash! 7 hops, your best this week'), findsOneWidget);
    expect(find.text('Landed in the ocean!'), findsNothing);
    expect(find.text(kBackToQuestsLabel), findsOneWidget);
    expect(find.text('Done'), findsNothing);
  });

  testWidgets('flag on: Share opens the image card sheet', (tester) async {
    await setSize(tester);
    await tester.pumpWidget(_app(flags: const UxV3Flags(habit: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('world-leap-share')));
    await tester.pumpAndSettle();
    expect(find.text('Share your World Leap'), findsOneWidget);
    expect(find.byKey(const Key('game-share-preview-story')), findsOneWidget);
    expect(find.text('Share as text'), findsOneWidget);
  });

  testWidgets("Back to today's quests opens the Play hub tab", (tester) async {
    await setSize(tester);
    await tester.pumpWidget(
      _app(flags: const UxV3Flags(habit: true), pushed: true),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
    expect(find.byType(WorldLeapResultScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('world-leap-back-to-quests')));
    await tester.pumpAndSettle();
    expect(find.byType(WorldLeapResultScreen), findsNothing);
    expect(NotificationService.instance.pendingTab.value, AppTab.play);
  });
}
