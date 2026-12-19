import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/commerce/commerce_flag.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/data/db/roavvy_database.dart';
import 'package:mobile_flutter/features/globe_replay/journey_result.dart';
import 'package:mobile_flutter/features/onboarding/first_result_extras.dart';
import 'package:mobile_flutter/features/onboarding/onboarding_flow.dart';
import 'package:mobile_flutter/features/onboarding/onboarding_profile.dart';
import 'package:mobile_flutter/features/onboarding/onboarding_v3_flow.dart';
import 'package:mobile_flutter/photo_scan_channel.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Harness {
  int permissionRequests = 0;
  bool? goToScan;
  late RoavvyDatabase db;
}

Future<_Harness> _pumpFlow(
  WidgetTester tester, {
  bool flag = true,
  String? region = 'AU',
}) async {
  final h = _Harness()..db = RoavvyDatabase(NativeDatabase.memory());
  addTearDown(h.db.close);
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        roavvyDatabaseProvider.overrideWithValue(h.db),
        uxV3FlagsProvider.overrideWithValue(UxV3Flags(firstRun: flag)),
        deviceRegionProvider.overrideWithValue(region),
        onboardingPhotoPermissionProvider.overrideWithValue(() async {
          h.permissionRequests++;
          return PhotoPermissionStatus.authorized;
        }),
      ],
      child: MaterialApp(
        home: OnboardingFlow(
          onComplete: ({bool goToScan = false}) async {
            h.goToScan = goToScan;
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return h;
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

const _primary = Key('onboarding-primary');
const _secondary = Key('onboarding-secondary');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Onboarding v3 flow', () {
    testWidgets('flag off keeps the legacy flow', (tester) async {
      await _pumpFlow(tester, flag: false);
      expect(find.byKey(const Key('onboarding-v3')), findsNothing);
      expect(find.text('Your travels, discovered'), findsOneWidget);
    });

    testWidgets('3 taps from Welcome reach the iOS photo prompt', (
      tester,
    ) async {
      final h = await _pumpFlow(tester);
      var taps = 0;
      expect(find.text('Where’s home?'), findsOneWidget);
      expect(find.text('Home: Australia'), findsOneWidget);
      await _tap(tester, _primary); // Continue (home suggested from locale)
      taps++;
      expect(
        find.text('How many countries do you think you’ve been to?'),
        findsOneWidget,
      );
      await _tap(tester, _primary); // Continue (the guess)
      taps++;
      expect(find.text('Let’s find your trips'), findsOneWidget);
      expect(h.permissionRequests, 0);
      await _tap(tester, _primary); // Find my trips
      taps++;
      expect(h.permissionRequests, 1);
      expect(taps, 3);
      expect(h.goToScan, isTrue);
      expect(await h.db.hasSeenOnboarding(), isTrue);

      final profile = await const OnboardingProfileStore().load();
      expect(profile.homeCountry, 'AU');
      expect(profile.firstGuess, 10);
    });

    testWidgets('progress dots announce the step', (tester) async {
      await _pumpFlow(tester);
      expect(find.bySemanticsLabel('Step 1 of 3'), findsOneWidget);
      await _tap(tester, _secondary);
      expect(find.bySemanticsLabel('Step 2 of 3'), findsOneWidget);
      await _tap(tester, _secondary);
      expect(find.bySemanticsLabel('Step 3 of 3'), findsOneWidget);
    });

    testWidgets('skipping both questions saves nothing; Not now skips scan', (
      tester,
    ) async {
      final h = await _pumpFlow(tester);
      await _tap(tester, _secondary); // Skip home
      await _tap(tester, _secondary); // Skip guess
      expect(find.text('Not now'), findsOneWidget);
      await _tap(tester, _secondary); // Not now
      expect(h.permissionRequests, 0);
      expect(h.goToScan, isFalse);
      expect(await h.db.hasSeenOnboarding(), isTrue);
      expect(
        await const OnboardingProfileStore().load(),
        OnboardingProfile.empty,
      );
    });

    testWidgets('search picks a home; slider sets the guess', (tester) async {
      await _pumpFlow(tester, region: null);
      // No suggestion and nothing picked: Continue waits for a choice.
      final continueBtn = tester.widget<FilledButton>(find.byKey(_primary));
      expect(continueBtn.onPressed, isNull);

      await tester.enterText(
        find.byKey(const Key('onboarding-home-search')),
        'japa',
      );
      await tester.pumpAndSettle();
      expect(find.text('Japan'), findsOneWidget);
      expect(find.text('France'), findsNothing);
      await _tap(tester, const Key('onboarding-home-JP'));
      expect(find.text('Home: Japan'), findsOneWidget);
      await _tap(tester, _primary);

      final slider = tester.widget<Slider>(
        find.byKey(const Key('onboarding-guess-slider')),
      );
      slider.onChanged!(60);
      await tester.pumpAndSettle();
      expect(find.text('60+'), findsWidgets);
      expect(find.text('Your passport needs more pages'), findsOneWidget);
      await _tap(tester, _primary);

      final profile = await const OnboardingProfileStore().load();
      expect(profile.homeCountry, 'JP');
      expect(profile.firstGuess, 60);
    });

    testWidgets('Back returns to the previous step', (tester) async {
      await _pumpFlow(tester);
      await _tap(tester, _secondary);
      await _tap(tester, const Key('onboarding-back'));
      expect(find.text('Where’s home?'), findsOneWidget);
    });

    testWidgets('the explainer says what is read and that photos stay', (
      tester,
    ) async {
      await _pumpFlow(tester);
      await _tap(tester, _secondary);
      await _tap(tester, _secondary);
      expect(
        find.text('We read where and when your photos were taken.'),
        findsOneWidget,
      );
      expect(find.text('Your photos never leave your phone.'), findsOneWidget);
      expect(find.text('Most libraries take a minute or two.'), findsOneWidget);
      expect(find.textContaining('explore'), findsNothing);
    });
  });

  group('OnboardingProfile store', () {
    test('saves, reloads and clears', () async {
      const store = OnboardingProfileStore();
      expect(await store.load(), OnboardingProfile.empty);
      await store.saveHomeCountry('gb');
      await store.saveFirstGuess(99);
      expect(
        await store.load(),
        const OnboardingProfile(homeCountry: 'GB', firstGuess: 60),
      );
      await store.saveHomeCountry(null);
      await store.saveFirstGuess(null);
      expect(await store.load(), OnboardingProfile.empty);
    });

    test('one-time claims return true once', () async {
      const store = OnboardingProfileStore();
      expect(await store.claimGuessReveal(), isTrue);
      expect(await store.claimGuessReveal(), isFalse);
      expect(await store.claimNotificationAsk(), isTrue);
      expect(await store.claimNotificationAsk(), isFalse);
    });

    test('provider reads the stored profile', () async {
      await const OnboardingProfileStore().saveFirstGuess(7);
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect((await c.read(onboardingProfileProvider.future)).firstGuess, 7);
    });

    test('home suggestion only for known countries', () {
      expect(suggestedHomeCountry('au'), 'AU');
      expect(suggestedHomeCountry(null), isNull);
      expect(suggestedHomeCountry('419'), isNull);
      expect(suggestedHomeCountry('ZZ'), isNull);
    });
  });

  group('guess copy', () {
    test('under, exact and over', () {
      expect(
        guessRevealLine(guess: 8, actual: 13),
        'You guessed 8. You’ve been to 13!',
      );
      expect(
        guessRevealLine(guess: 13, actual: 13),
        'You guessed 13. Spot on — you’ve been to 13!',
      );
      final over = guessRevealLine(guess: 20, actual: 13);
      expect(
        over,
        startsWith('You guessed 20. Your photos found 13 countries'),
      );
      expect(over, isNot(contains('only')));
      expect(
        guessRevealLine(guess: 60, actual: 61),
        startsWith('You guessed 60+.'),
      );
      expect(guessRevealLine(guess: 5, actual: 1), contains('found 1 country'));
    });

    test('playful labels across the range', () {
      final labels = {for (var g = 0; g <= 60; g++) guessLabel(g)};
      expect(labels.length, greaterThanOrEqualTo(6));
      expect(guessNumber(60), '60+');
      expect(guessNumber(12), '12');
    });
  });

  group('first result extras', () {
    late int hasRequestedCalls;
    late int requests;
    late bool systemAsked;

    setUp(() {
      hasRequestedCalls = 0;
      requests = 0;
      systemAsked = false;
    });

    Future<void> pumpResult(
      WidgetTester tester, {
      bool flag = true,
      JourneyResultKind kind = JourneyResultKind.firstScan,
      List<String> codes = const [
        'FR',
        'JP',
        'GB',
        'US',
        'IT',
        'ES',
        'DE',
        'PT',
        'NL',
        'BE',
        'CH',
        'AT',
        'GR',
      ],
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commerceEnabledProvider.overrideWithValue(false),
            uxV3FlagsProvider.overrideWithValue(UxV3Flags(firstRun: flag)),
            notificationPermissionGateProvider.overrideWithValue(
              NotificationPermissionGate(
                hasRequested: () async {
                  hasRequestedCalls++;
                  return systemAsked;
                },
                request: () async {
                  requests++;
                  systemAsked = true;
                  return true;
                },
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: JourneyResultPanel(
                result: JourneyResult(kind: kind, totalCodes: codes),
                onDismiss: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('guess line shows once on the first result', (tester) async {
      await const OnboardingProfileStore().saveFirstGuess(8);
      await pumpResult(tester);
      expect(find.text('You guessed 8. You’ve been to 13!'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpResult(tester);
      expect(find.byKey(const Key('first-guess-line')), findsNothing);
    });

    testWidgets('no guess line without a guess', (tester) async {
      await pumpResult(tester);
      expect(find.byKey(const Key('first-guess-line')), findsNothing);
    });

    testWidgets('no guess line with the flag off', (tester) async {
      await const OnboardingProfileStore().saveFirstGuess(8);
      await pumpResult(tester, flag: false);
      expect(find.byKey(const Key('first-guess-line')), findsNothing);
    });

    testWidgets('notification ask shows once; Turn on asks iOS', (
      tester,
    ) async {
      await pumpResult(tester);
      expect(find.text('Tell me when a memory turns one'), findsOneWidget);
      await tester.tap(find.byKey(const Key('notification-ask-turn-on')));
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(find.byKey(const Key('notification-ask')), findsNothing);

      // Next result: never again, even if the system state were reset.
      systemAsked = false;
      await tester.pumpWidget(const SizedBox());
      await pumpResult(tester);
      expect(find.byKey(const Key('notification-ask')), findsNothing);
    });

    testWidgets('no notification ask with the flag off', (tester) async {
      await pumpResult(tester, flag: false);
      expect(find.byKey(const Key('notification-ask')), findsNothing);
      expect(hasRequestedCalls, 0);
    });

    testWidgets('no notification ask when iOS already asked', (tester) async {
      systemAsked = true;
      await pumpResult(tester);
      expect(find.byKey(const Key('notification-ask')), findsNothing);
      // The one-time ask is still available for later.
      expect(
        await const OnboardingProfileStore().claimNotificationAsk(),
        isTrue,
      );
    });

    testWidgets('limited access keeps "Allow all photos"', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            commerceEnabledProvider.overrideWithValue(false),
            uxV3FlagsProvider.overrideWithValue(UxV3Flags.allOn),
            notificationPermissionGateProvider.overrideWithValue(
              NotificationPermissionGate(
                hasRequested: () async => true,
                request: () async => true,
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: JourneyResultPanel(
                result: const JourneyResult(
                  kind: JourneyResultKind.firstScan,
                  totalCodes: ['FR'],
                  limitedAccess: true,
                ),
                onDismiss: () {},
                onOpenSettings: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('only see the photos you selected'),
        findsOneWidget,
      );
      expect(find.text('Allow all photos'), findsOneWidget);
    });
  });
}
