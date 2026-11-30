import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/core/env/app_env.dart';

void main() {
  group('AppEnv.resolve', () {
    test('define wins when no flavor', () {
      expect(
        AppEnv.resolve(define: 'prod', flavor: null, isRelease: true),
        AppEnv.prod,
      );
      expect(
        AppEnv.resolve(define: 'dev', flavor: null, isRelease: false),
        AppEnv.dev,
      );
    });

    test('flavor wins when no define', () {
      expect(
        AppEnv.resolve(define: '', flavor: 'prod', isRelease: true),
        AppEnv.prod,
      );
      expect(
        AppEnv.resolve(define: '', flavor: 'dev', isRelease: true),
        AppEnv.dev,
      );
    });

    test('matching define and flavor are accepted', () {
      expect(
        AppEnv.resolve(define: 'dev', flavor: 'dev', isRelease: true),
        AppEnv.dev,
      );
    });

    test('mismatch fails fast in every build mode', () {
      for (final release in [true, false]) {
        expect(
          () =>
              AppEnv.resolve(define: 'prod', flavor: 'dev', isRelease: release),
          throwsA(isA<StateError>()),
        );
        expect(
          () =>
              AppEnv.resolve(define: 'dev', flavor: 'prod', isRelease: release),
          throwsA(isA<StateError>()),
        );
      }
    });

    test('debug without either defaults to dev', () {
      expect(
        AppEnv.resolve(define: '', flavor: null, isRelease: false),
        AppEnv.dev,
      );
    });

    test('release without either is refused', () {
      expect(
        () => AppEnv.resolve(define: '', flavor: null, isRelease: true),
        throwsA(isA<StateError>()),
      );
    });

    test('unknown values are refused', () {
      expect(
        () => AppEnv.resolve(define: 'staging', flavor: null, isRelease: false),
        throwsA(isA<StateError>()),
      );
      expect(
        () => AppEnv.resolve(define: '', flavor: 'qa', isRelease: false),
        throwsA(isA<StateError>()),
      );
    });
  });

  test('projects, schemes and prod flag', () {
    expect(AppEnv.dev.projectId, 'roavvy-dev');
    expect(AppEnv.prod.projectId, 'roavvy-prod');
    expect(AppEnv.prod.urlScheme, 'roavvy');
    expect(AppEnv.dev.urlScheme, 'roavvy-dev');
    expect(AppEnv.prod.isProd, isTrue);
    expect(AppEnv.dev.isProd, isFalse);
  });

  test('each env points at its own Firebase project', () {
    expect(AppEnv.prod.firebaseOptions.projectId, 'roavvy-prod');
    expect(AppEnv.dev.firebaseOptions.projectId, 'roavvy-dev');
    expect(AppEnv.dev.firebaseOptions.appId, isNot(contains('457696483088')));
  });

  test('Facebook login only in prod', () {
    expect(AppEnv.prod.supportsFacebookLogin, isTrue);
    expect(AppEnv.dev.supportsFacebookLogin, isFalse);
  });
}
