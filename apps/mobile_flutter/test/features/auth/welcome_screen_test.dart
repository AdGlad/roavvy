import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/auth/welcome_screen.dart';

void main() {
  late List<String> calls;

  Future<GoRouter> pump(
    WidgetTester tester, {
    bool termsAccepted = false,
  }) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final router = GoRouter(
      initialLocation: '/welcome',
      routes: [
        GoRoute(path: '/welcome', builder: (c, s) => const WelcomeScreen()),
        GoRoute(
          path: '/login',
          builder: (c, s) => const Scaffold(body: Text('sign-in screen')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          termsAcceptedProvider.overrideWith((ref) async => termsAccepted),
          acceptTermsProvider.overrideWithValue(() async => calls.add('terms')),
          anonymousSignInProvider.overrideWithValue(
            () async => calls.add('anon'),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  setUp(() => calls = []);

  FilledButton startButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const Key('welcome-start')));

  testWidgets('shows the welcome copy and both actions', (tester) async {
    await pump(tester);
    expect(find.text('Discover everywhere you’ve been'), findsOneWidget);
    expect(find.text('Start exploring'), findsOneWidget);
    expect(find.text('I already have an account'), findsOneWidget);
    expect(
      find.textContaining('By continuing you agree to the'),
      findsOneWidget,
    );
    expect(find.text('Sign in to continue'), findsNothing);
  });

  testWidgets('Start exploring needs the Terms ticked', (tester) async {
    await pump(tester);
    expect(startButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pump();
    expect(calls, isEmpty);
  });

  testWidgets('ticking and starting accepts Terms then signs in anonymously', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('welcome-terms-checkbox')));
    await tester.pump();
    expect(startButton(tester).onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();
    expect(calls, ['terms', 'anon']);
  });

  testWidgets('already accepted Terms start ticked', (tester) async {
    await pump(tester, termsAccepted: true);
    expect(startButton(tester).onPressed, isNotNull);
  });

  testWidgets('a failed anonymous sign-in shows an error', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          termsAcceptedProvider.overrideWith((ref) async => true),
          acceptTermsProvider.overrideWithValue(() async {}),
          anonymousSignInProvider.overrideWithValue(
            () async => throw Exception('offline'),
          ),
        ],
        child: const MaterialApp(home: WelcomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('welcome-start')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('welcome-error')), findsOneWidget);
  });

  testWidgets('I already have an account opens the sign-in screen', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('welcome-have-account')));
    await tester.pumpAndSettle();
    expect(find.text('sign-in screen'), findsOneWidget);
    expect(calls, isEmpty);
  });
}
