import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/notification_service.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/features/badges/badges_host.dart';
import 'package:mobile_flutter/features/badges/badges_model.dart';
import 'package:mobile_flutter/features/badges/badges_providers.dart';
import 'package:mobile_flutter/features/badges/badges_screen.dart';
import 'package:mobile_flutter/features/celebration/celebration_event.dart';
import 'package:mobile_flutter/features/celebration/celebration_moment_view.dart';
import 'package:shared_models/shared_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _trip = TripRecord(
  id: 'trip-jp',
  countryCode: 'JP',
  startedOn: DateTime.utc(2024, 4, 2),
  endedOn: DateTime.utc(2024, 4, 20),
  photoCount: 40,
  isManual: false,
);

BadgesModel _model() => BadgesModel.build(
  unlockedAt: {
    'countries_1': DateTime.utc(2023, 1, 1),
    'countries_3': DateTime.utc(2024, 4, 3),
  },
  progress: AchievementProgress.fromCountryCodes(['JP', 'FR', 'DE', 'ES']),
  records: {
    PersonalRecordIds.longestTrip: PersonalRecord(
      id: PersonalRecordIds.longestTrip,
      value: 18,
      setAt: DateTime.utc(2024, 4, 20),
      tripIds: const ['trip-jp'],
    ),
  },
  surprises: {
    SurpriseBadgeIds.islandHopper: SurpriseUnlock(
      badgeId: SurpriseBadgeIds.islandHopper,
      unlockedAt: DateTime.utc(2024, 4, 10),
      tripIds: const ['trip-jp'],
    ),
  },
);

List<Override> _overrides({
  UxV3Flags flags = UxV3Flags.allOn,
  BadgeShareLauncher? share,
}) => [
  uxV3FlagsProvider.overrideWithValue(flags),
  badgesModelProvider.overrideWith((_) async => _model()),
  tripListProvider.overrideWith((_) async => [_trip]),
  if (share != null) badgeShareLauncherProvider.overrideWithValue(share),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() {
    // Seeded with nothing seen: every earned badge is new.
    SharedPreferences.setMockInitialValues({
      BadgeSeenStore.kSeededKey: true,
      BadgeSeenStore.kSeenKey: <String>[],
    });
  });

  Future<ProviderContainer> pumpScreen(
    WidgetTester tester, {
    String? focusId,
    BadgeShareLauncher? share,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final container = ProviderContainer(overrides: _overrides(share: share));
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: BadgesScreen(focusId: focusId)),
      ),
    );
    await _settle(tester);
    return container;
  }

  testWidgets('header, shelf, records, surprises and locked sections', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(find.text('4'), findsOneWidget); // 2 + 1 record + 1 surprise
    expect(find.text('Newest: Longest trip'), findsOneWidget);
    for (final s in ['Shelf', 'Records', 'Surprises']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.byKey(const Key('badges-hidden-surprises')), findsOneWidget);
    // Hidden surprises are not named until earned.
    expect(find.text('Return Ticket'), findsNothing);
  });

  testWidgets('every achievement is reachable: one tap opens its detail', (
    tester,
  ) async {
    await pumpScreen(tester);
    final list = find.byKey(const Key('badges-list'));
    for (final a in kAchievements) {
      final cell = find.byKey(Key('badge-cell-${a.id}'));
      await tester.scrollUntilVisible(
        cell,
        200,
        scrollable:
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
      );
      expect(cell, findsOneWidget, reason: a.id);
    }
    // Opening one: emblem, how to earn, progress.
    // The last cell scrolled to is still on screen.
    await tester.tap(find.byKey(Key('badge-cell-${kAchievements.last.id}')));
    await _settle(tester);
    expect(find.byKey(const Key('badge-detail-sheet')), findsOneWidget);
    expect(find.textContaining('How to earn'), findsOneWidget);
    expect(find.byKey(const Key('badge-share')), findsNothing); // locked
  });

  testWidgets('share works for an unlocked badge', (tester) async {
    BadgeEntry? shared;
    await pumpScreen(tester, share: (_, b) async => shared = b);
    await tester.tap(find.byKey(const Key('badge-cell-countries_3')));
    await _settle(tester);
    expect(find.text('Earned 3 Apr 2024'), findsOneWidget);
    await tester.tap(find.byKey(const Key('badge-share')));
    await _settle(tester);
    expect(shared?.id, 'countries_3');
    expect(badgeShareText(shared!), contains('Triple Stamp'));
  });

  testWidgets('record detail links to its trip; next badge in the series', (
    tester,
  ) async {
    await pumpScreen(tester, focusId: PersonalRecordIds.longestTrip);
    expect(find.byKey(const Key('badge-detail-sheet')), findsOneWidget);
    expect(find.byKey(const Key('badge-detail-trip')), findsOneWidget);
    expect(find.text('Earned on your trip to Japan'), findsOneWidget);
    Navigator.of(tester.element(find.byType(BadgesScreen))).pop();
    await _settle(tester);

    await tester.tap(find.byKey(const Key('badge-cell-countries_1')));
    await _settle(tester);
    expect(find.text('Next: Triple Stamp'), findsOneWidget);
  });

  testWidgets('new-badge dot shows, then clears once seen', (tester) async {
    final container = ProviderContainer(overrides: _overrides());
    addTearDown(container.dispose);
    await container.read(unseenBadgeKeysProvider.future);
    expect(container.read(hasUnseenBadgesProvider), isTrue);
    container.dispose();

    final c = await pumpScreen(tester);
    // Dots stay for this visit...
    expect(find.byKey(const Key('badge-new-dot-countries_3')), findsOneWidget);
    // ...but the You tab dot clears.
    await c.read(unseenBadgeKeysProvider.future);
    expect(c.read(hasUnseenBadgesProvider), isFalse);
    // Opening a badge clears its own dot.
    await tester.tap(find.byKey(const Key('badge-cell-countries_3')));
    await _settle(tester);
    Navigator.of(tester.element(find.byType(BadgesScreen))).pop();
    await _settle(tester);
    expect(find.byKey(const Key('badge-new-dot-countries_3')), findsNothing);
  });

  testWidgets('first load seeds everything seen (no dots for history)', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpScreen(tester);
    expect(find.byKey(const Key('badge-new-dot-countries_3')), findsNothing);
  });

  group('entry points', () {
    testWidgets('achievement notification deep link opens focused badge', (
      tester,
    ) async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: BadgesHost())),
        ),
      );
      await _settle(tester);
      NotificationService.instance.pendingBadgeId.value = 'countries_3';
      await _settle(tester);
      expect(find.byType(BadgesScreen), findsOneWidget);
      expect(find.byKey(const Key('badge-detail-sheet')), findsOneWidget);
      expect(NotificationService.instance.pendingBadgeId.value, isNull);
    });

    testWidgets('flag off: the deep link does not open Badges', (tester) async {
      final container = ProviderContainer(
        overrides: _overrides(flags: UxV3Flags.off),
      );
      addTearDown(container.dispose);
      addTearDown(
        () => NotificationService.instance.pendingBadgeId.value = null,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: BadgesHost())),
        ),
      );
      NotificationService.instance.pendingBadgeId.value = 'countries_3';
      await _settle(tester);
      expect(find.byType(BadgesScreen), findsNothing);
      expect(container.read(hasUnseenBadgesProvider), isFalse);
    });

    testWidgets('celebration moment: See all badges opens the badge', (
      tester,
    ) async {
      final container = ProviderContainer(overrides: _overrides());
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Builder(
              builder:
                  (context) => TextButton(
                    onPressed:
                        () => showCelebrationMoment(
                          context,
                          const CelebrationMoment(
                            kind: CelebrationMomentKind.record,
                            headline: 'LONGEST TRIP',
                            praise: '18 nights.',
                            badgeId: PersonalRecordIds.longestTrip,
                          ),
                          playSound: false,
                          still: true,
                        ),
                    child: const Text('go'),
                  ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('celebration-see-all-badges')));
      await _settle(tester);
      expect(find.byType(BadgesScreen), findsOneWidget);
      expect(find.byKey(const Key('badge-detail-sheet')), findsOneWidget);
    });

    testWidgets('flag off: no See all badges on a moment', (tester) async {
      final container = ProviderContainer(
        overrides: _overrides(flags: UxV3Flags.off),
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: CelebrationMomentView(
              moment: CelebrationMoment(
                kind: CelebrationMomentKind.record,
                headline: 'LONGEST TRIP',
                praise: '18 nights.',
              ),
              still: true,
              playSound: false,
            ),
          ),
        ),
      );
      await _settle(tester);
      expect(find.byKey(const Key('celebration-see-all-badges')), findsNothing);
    });
  });
}
