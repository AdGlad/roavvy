import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_flutter/features/auth/auth_redirect.dart';

String? _r(
  String path, {
  bool loading = false,
  bool loggedIn = false,
  bool flag = false,
  bool web = false,
}) => resolveAuthRedirect(
  path: path,
  isLoading: loading,
  isLoggedIn: loggedIn,
  firstRunV3: flag,
  isWeb: web,
);

void main() {
  group('flag off (pre-M356 behaviour)', () {
    test('signed out app route goes to /login', () {
      expect(_r('/app'), '/login');
    });
    test('/welcome is not reachable', () {
      expect(_r('/welcome'), '/login');
    });
    test('signed in moves off /login', () {
      expect(_r('/login', loggedIn: true), '/app');
      expect(_r('/app', loggedIn: true), isNull);
    });
    test('native / always enters the app; loading waits', () {
      expect(_r('/'), '/app');
      expect(_r('/app', loading: true), isNull);
    });
  });

  group('flag on', () {
    test('signed out app route goes to Welcome, never /login', () {
      expect(_r('/app', flag: true), '/welcome');
      expect(_r('/welcome', flag: true), isNull);
    });
    test('"I already have an account" can still open /login', () {
      expect(_r('/login', flag: true), isNull);
    });
    test('signed in (incl. anonymous) moves off Welcome and /login', () {
      expect(_r('/welcome', flag: true, loggedIn: true), '/app');
      expect(_r('/login', flag: true, loggedIn: true), '/app');
    });
    test('web keeps the sign-in gate', () {
      expect(_r('/app', flag: true, web: true), '/login');
      expect(_r('/welcome', flag: true, web: true), '/login');
      expect(_r('/', flag: true, web: true), isNull);
    });
  });

  Future<GoRouter> pumpRouter(
    WidgetTester tester, {
    required bool flag,
    required bool Function() loggedIn,
  }) async {
    final router = GoRouter(
      initialLocation: '/app',
      redirect:
          (context, state) => resolveAuthRedirect(
            path: state.uri.path,
            isLoading: false,
            isLoggedIn: loggedIn(),
            firstRunV3: flag,
            isWeb: false,
          ),
      routes: [
        GoRoute(path: '/login', builder: (c, s) => const Text('login')),
        GoRoute(path: '/welcome', builder: (c, s) => const Text('welcome')),
        GoRoute(path: '/app', builder: (c, s) => const Text('app')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('GoRouter, flag on: fresh install shows Welcome, then the app', (
    tester,
  ) async {
    var loggedIn = false;
    final router = await pumpRouter(
      tester,
      flag: true,
      loggedIn: () => loggedIn,
    );
    expect(find.text('welcome'), findsOneWidget);
    expect(find.text('login'), findsNothing);

    loggedIn = true; // anonymous sign-in completed
    router.refresh();
    await tester.pumpAndSettle();
    expect(find.text('app'), findsOneWidget);
  });

  testWidgets('GoRouter, flag off: fresh install shows sign-in', (
    tester,
  ) async {
    await pumpRouter(tester, flag: false, loggedIn: () => false);
    expect(find.text('login'), findsOneWidget);
    expect(find.text('welcome'), findsNothing);
  });
}
