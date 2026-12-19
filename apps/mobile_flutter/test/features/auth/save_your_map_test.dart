import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/ux_v3_flags.dart';
import 'package:mobile_flutter/features/auth/account_link_service.dart';
import 'package:mobile_flutter/features/auth/save_your_map.dart';
import 'package:mobile_flutter/features/auth/save_your_map_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Link service whose outcome the test chooses; records calls.
class _FakeLinkService extends AccountLinkService {
  _FakeLinkService(this.outcome);

  final LinkOutcome outcome;
  final linked = <AuthCredential>[];
  final switched = <AuthCredential>[];

  @override
  Future<LinkOutcome> link(AuthCredential credential) async {
    linked.add(credential);
    return outcome;
  }

  @override
  Future<void> switchTo(AuthCredential credential) async {
    switched.add(credential);
  }
}

final _google = GoogleAuthProvider.credential(idToken: 'g');

void main() {
  late List<String> flushed;

  setUp(() {
    flushed = [];
    SharedPreferences.setMockInitialValues({});
  });

  List<Override> overrides(
    _FakeLinkService service, {
    bool anonymous = true,
    bool flag = true,
  }) => [
    uxV3FlagsProvider.overrideWithValue(UxV3Flags(firstRun: flag)),
    isAnonymousUserProvider.overrideWithValue(anonymous),
    accountLinkServiceProvider.overrideWithValue(service),
    saveMapCredentialsProvider.overrideWithValue(
      SaveMapCredentials(
        appleCredential: () async => _google,
        googleCredential: () async => _google,
        appleAvailable: true,
      ),
    ),
    saveMapFlushProvider.overrideWithValue((uid) async => flushed.add(uid)),
  ];

  /// A button that opens the sheet and shows its result.
  Future<void> pumpOpener(WidgetTester tester, _FakeLinkService service) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(service),
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return _ResultHolder(
                  open: () => showSaveYourMapSheet(context),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  group('sheet', () {
    testWidgets('offers Apple, Google and email', (tester) async {
      await pumpOpener(tester, _FakeLinkService(const LinkCancelled()));
      expect(find.text('Save your map'), findsOneWidget);
      expect(find.text('Continue with Apple'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      await tester.tap(find.byKey(const Key('save-map-use-email')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-map-email')), findsOneWidget);
    });

    testWidgets('link success keeps the account and flushes data', (
      tester,
    ) async {
      final service = _FakeLinkService(const LinkSucceeded('anon-uid'));
      await pumpOpener(tester, service);
      await tester.tap(find.byKey(const Key('save-map-google')));
      await tester.pumpAndSettle();

      expect(service.linked, [_google]);
      expect(service.switched, isEmpty);
      expect(flushed, ['anon-uid']);
      expect(find.text('result: linked'), findsOneWidget);
    });

    testWidgets('conflict asks; Keep this map changes nothing', (tester) async {
      final service = _FakeLinkService(LinkConflict(_google));
      await pumpOpener(tester, service);
      await tester.tap(find.byKey(const Key('save-map-apple')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save-map-conflict')), findsOneWidget);
      await tester.tap(find.byKey(const Key('save-map-conflict-keep')));
      await tester.pumpAndSettle();

      expect(service.switched, isEmpty);
      // Still on the sheet: the user can pick another way or close.
      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets('conflict: Switch to that account only when chosen', (
      tester,
    ) async {
      final service = _FakeLinkService(LinkConflict(_google));
      await pumpOpener(tester, service);
      await tester.tap(find.byKey(const Key('save-map-google')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-map-conflict-switch')));
      await tester.pumpAndSettle();

      expect(service.switched, [_google]);
      expect(flushed, isEmpty);
      expect(find.text('result: switched'), findsOneWidget);
    });

    testWidgets('a failure shows the message', (tester) async {
      await pumpOpener(tester, _FakeLinkService(const LinkFailed('Nope.')));
      await tester.tap(find.byKey(const Key('save-map-google')));
      await tester.pumpAndSettle();
      expect(find.text('Nope.'), findsOneWidget);
    });

    testWidgets('email links an email credential', (tester) async {
      final service = _FakeLinkService(const LinkSucceeded('anon-uid'));
      await pumpOpener(tester, service);
      await tester.tap(find.byKey(const Key('save-map-use-email')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('save-map-email')), 'a@b.co');
      await tester.enterText(
        find.byKey(const Key('save-map-password')),
        'secret1',
      );
      await tester.tap(find.byKey(const Key('save-map-email-submit')));
      await tester.pumpAndSettle();

      expect(service.linked.single, isA<EmailAuthCredential>());
      expect(find.text('result: linked'), findsOneWidget);
    });
  });

  group('result prompt', () {
    Future<void> pumpPrompt(
      WidgetTester tester, {
      required int count,
      bool anonymous = true,
      bool flag = true,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(
            _FakeLinkService(const LinkCancelled()),
            anonymous: anonymous,
            flag: flag,
          ),
          child: MaterialApp(
            home: Scaffold(
              body: SaveYourMapResultPrompt(
                key: ValueKey(count),
                countryCount: count,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    final card = find.byKey(const Key('save-your-map-card'));

    testWidgets('flag off: nothing', (tester) async {
      await pumpPrompt(tester, count: 3, flag: false);
      expect(card, findsNothing);
    });

    testWidgets('linked user: nothing', (tester) async {
      await pumpPrompt(tester, count: 3, anonymous: false);
      expect(card, findsNothing);
    });

    testWidgets('anonymous: shows, dismisses, returns only after a new '
        'country, max 3 times', (tester) async {
      await pumpPrompt(tester, count: 3);
      expect(card, findsOneWidget);
      await tester.tap(find.byKey(const Key('save-your-map-dismiss')));
      await tester.pumpAndSettle();
      expect(card, findsNothing);

      await pumpPrompt(tester, count: 3); // same map
      expect(card, findsNothing);

      await pumpPrompt(tester, count: 4);
      expect(card, findsOneWidget);
      await pumpPrompt(tester, count: 5);
      expect(card, findsOneWidget);
      await pumpPrompt(tester, count: 6); // fourth time
      expect(card, findsNothing);

      expect(
        await const SaveYourMapPromptStore().load(),
        const SaveYourMapPromptState(timesShown: 3, lastShownAtCount: 5),
      );
    });
  });
}

class _ResultHolder extends StatefulWidget {
  const _ResultHolder({required this.open});

  final Future<SaveMapResult> Function() open;

  @override
  State<_ResultHolder> createState() => _ResultHolderState();
}

class _ResultHolderState extends State<_ResultHolder> {
  SaveMapResult? _result;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      TextButton(
        onPressed: () async {
          final r = await widget.open();
          setState(() => _result = r);
        },
        child: const Text('open'),
      ),
      if (_result != null) Text('result: ${_result!.name}'),
    ],
  );
}
