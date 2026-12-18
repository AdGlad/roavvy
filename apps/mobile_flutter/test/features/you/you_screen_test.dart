import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/theme/theme_mode_provider.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/achievement_repository.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/data/region_repository.dart';
import 'package:mobile_flutter/data/trip_repository.dart';
import 'package:mobile_flutter/data/visit_repository.dart';
import 'package:mobile_flutter/data/xp_repository.dart';
import 'package:mobile_flutter/features/auth/save_your_map.dart';
import 'package:mobile_flutter/features/badges/badges_screen.dart';
import 'package:mobile_flutter/features/journey/year_recap_flags.dart';
import 'package:mobile_flutter/features/memory/memory_anniversary_photo.dart';
import 'package:mobile_flutter/features/settings/notification_settings_screen.dart';
import 'package:mobile_flutter/features/settings/privacy_account_screen.dart';
import 'package:mobile_flutter/features/stats/stats_story.dart';
import 'package:mobile_flutter/features/you/you_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

RoavvyDatabase _db() => RoavvyDatabase(NativeDatabase.memory());

const _anon = YouAccount(anonymous: true);
const _linked = YouAccount(
  anonymous: false,
  name: 'Ada Lovelace',
  email: 'ada@example.com',
);

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late ProviderContainer container;

  Future<void> pump(
    WidgetTester tester, {
    YouAccount account = _anon,
    bool commerce = false,
    UxV3Flags flags = UxV3Flags.allOn,
    Future<void> Function()? onSignOut,
  }) async {
    tester.view.devicePixelRatio = 1;
    // Tall enough that every sliver (header → story → settings) is built.
    tester.view.physicalSize = const Size(600, 6000);
    addTearDown(tester.view.reset);
    final db = _db();
    container = ProviderContainer(
      overrides: [
        commerceBuildProvider.overrideWithValue(commerce),
        commerceRemoteSwitchProvider.overrideWithValue(true),
        roavvyDatabaseProvider.overrideWithValue(db),
        visitRepositoryProvider.overrideWithValue(VisitRepository(db)),
        achievementRepositoryProvider.overrideWithValue(
          AchievementRepository(db),
        ),
        tripRepositoryProvider.overrideWithValue(TripRepository(db)),
        regionRepositoryProvider.overrideWithValue(RegionRepository(db)),
        xpRepositoryProvider.overrideWithValue(XpRepository(db)),
        currentUidProvider.overrideWithValue(null),
        todaysMemoriesProvider.overrideWith(
          (ref) => Future<List<MemoryAnniversaryPhoto>>.value([]),
        ),
        yearRecapV2Provider.overrideWithValue(true),
        uxV3FlagsProvider.overrideWithValue(flags),
        youAccountProvider.overrideWithValue(account),
        isAnonymousUserProvider.overrideWithValue(account.anonymous),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(body: YouScreen(onSignOut: onSignOut)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1500));
  }

  group('header', () {
    testWidgets('anonymous: Traveller, not saved, Save your map card', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('You'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('you-name'))).data,
        'Traveller',
      );
      expect(find.text('Your map is only on this phone'), findsOneWidget);
      expect(find.byKey(const Key('save-your-map-card')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('you-avatar')),
          matching: find.text('T'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('linked: name and initial, saved, no Save your map card', (
      tester,
    ) async {
      await pump(tester, account: _linked);
      expect(
        tester.widget<Text>(find.byKey(const Key('you-name'))).data,
        'Ada Lovelace',
      );
      expect(find.text('Your map is saved'), findsOneWidget);
      expect(find.byKey(const Key('save-your-map-card')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('you-avatar')),
          matching: find.text('A'),
        ),
        findsOneWidget,
      );
      expect(find.text('ada@example.com'), findsOneWidget); // Account row
    });

    testWidgets('level chip, XP bar and XP to next level', (tester) async {
      await pump(tester);
      expect(find.byKey(const Key('you-level-chip')), findsOneWidget);
      expect(find.byKey(const Key('you-xp-bar')), findsOneWidget);
      final toNext =
          tester.widget<Text>(find.byKey(const Key('you-xp-to-next'))).data!;
      expect(toNext, matches(RegExp(r'^\d+ XP to ')));
    });

    testWidgets('badges, records and countries tiles', (tester) async {
      await pump(tester);
      for (final k in [
        'you-tile-badges',
        'you-tile-records',
        'you-tile-countries',
      ]) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      expect(find.text('Countries'), findsOneWidget);
    });

    testWidgets('badges tile opens the Badges screen', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('you-tile-badges')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(BadgesScreen), findsOneWidget);
    });

    testWidgets('records tile scrolls to the Records section', (tester) async {
      // A phone-sized viewport so the tap has to scroll.
      await pump(tester);
      tester.view.physicalSize = const Size(600, 800);
      await tester.pump();
      await tester.tap(find.byKey(const Key('you-tile-records')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final records = find.byKey(
        statsStorySectionKey(StatsStorySection.records),
      );
      expect(records, findsOneWidget);
      // Scrolled to the top of the viewport (it starts below the header).
      expect(tester.getTopLeft(records).dy, lessThan(100));
    });
  });

  testWidgets('embeds the Stats story without its own app bar and header', (
    tester,
  ) async {
    await pump(tester);
    expect(
      find.byKey(statsStorySectionKey(StatsStorySection.records)),
      findsOneWidget,
    );
    expect(
      find.byKey(statsStorySectionKey(StatsStorySection.header)),
      findsNothing,
    );
    expect(find.text('Stats'), findsNothing);
    expect(find.byKey(const Key('invite-card')), findsOneWidget);
  });

  group('settings: every former Map menu item is reachable', () {
    testWidgets('rows present (commerce off: no Orders)', (tester) async {
      await pump(tester);
      for (final k in [
        'celebration-mode',
        'you-notifications',
        'you-privacy',
        'you-account',
        'you-legal',
        'you-privacy-policy',
        'you-about',
        'you-dark-mode',
        'you-clear-history',
        'you-sign-out',
      ]) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
      expect(find.byKey(const Key('you-orders')), findsNothing);
    });

    testWidgets('commerce on: Orders row', (tester) async {
      await pump(tester, commerce: true);
      expect(find.byKey(const Key('you-orders')), findsOneWidget);
    });

    testWidgets('Notifications opens the M366 screen', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('you-notifications')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(NotificationSettingsScreen), findsOneWidget);
    });

    testWidgets('Privacy opens Privacy & account', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('you-privacy')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PrivacyAccountScreen), findsOneWidget);
    });

    testWidgets('Dark mode switch toggles the theme', (tester) async {
      await pump(tester);
      final before = container.read(themeModeProvider);
      await tester.tap(find.byKey(const Key('you-dark-mode')));
      await tester.pump();
      expect(container.read(themeModeProvider), isNot(before));
    });

    testWidgets('Clear travel history asks first', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('you-clear-history')));
      await tester.pump();
      expect(find.text('Delete all travel history?'), findsOneWidget);
    });

    testWidgets('anonymous sign-out keeps the M356 warning', (tester) async {
      var signedOut = false;
      await pump(tester, onSignOut: () async => signedOut = true);
      await tester.tap(find.byKey(const Key('you-sign-out')));
      await tester.pump();
      expect(find.byKey(const Key('anon-sign-out-confirm')), findsOneWidget);
      await tester.tap(find.byKey(const Key('anon-sign-out-anyway')));
      await tester.pump();
      expect(signedOut, isTrue);
    });

    testWidgets('linked sign-out goes straight through', (tester) async {
      var signedOut = false;
      await pump(
        tester,
        account: _linked,
        onSignOut: () async => signedOut = true,
      );
      await tester.tap(find.byKey(const Key('you-sign-out')));
      await tester.pump();
      expect(find.byKey(const Key('anon-sign-out-confirm')), findsNothing);
      expect(signedOut, isTrue);
    });
  });
}
