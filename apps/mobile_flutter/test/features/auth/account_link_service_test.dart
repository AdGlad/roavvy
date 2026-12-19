import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/auth/account_link_service.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuth extends Mock implements FirebaseAuth {}

class _MockUser extends Mock implements User {}

class _MockCredential extends Mock implements UserCredential {}

void main() {
  late _MockAuth auth;
  late _MockUser user;
  late AccountLinkService service;
  final credential = GoogleAuthProvider.credential(
    idToken: 'id',
    accessToken: 'a',
  );

  setUpAll(() {
    registerFallbackValue(credential);
  });

  setUp(() {
    auth = _MockAuth();
    user = _MockUser();
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.uid).thenReturn('anon-uid');
    service = AccountLinkService(auth: auth);
  });

  test('success keeps the same uid and never signs in elsewhere', () async {
    final result = _MockCredential();
    when(() => result.user).thenReturn(user);
    when(() => user.linkWithCredential(any())).thenAnswer((_) async => result);

    final outcome = await service.link(credential);

    expect(outcome, isA<LinkSucceeded>());
    expect((outcome as LinkSucceeded).uid, 'anon-uid');
    verifyNever(() => auth.signInWithCredential(any()));
  });

  for (final code in kLinkConflictCodes) {
    test('$code is a conflict, not a silent switch', () async {
      when(
        () => user.linkWithCredential(any()),
      ).thenThrow(FirebaseAuthException(code: code));

      final outcome = await service.link(credential);

      expect(outcome, isA<LinkConflict>());
      expect((outcome as LinkConflict).credential, same(credential));
      verifyNever(() => auth.signInWithCredential(any()));
    });
  }

  test('conflict prefers the credential Firebase hands back', () async {
    final fresh = GoogleAuthProvider.credential(idToken: 'fresh');
    when(() => user.linkWithCredential(any())).thenThrow(
      FirebaseAuthException(
        code: 'credential-already-in-use',
        credential: fresh,
      ),
    );

    final outcome = await service.link(credential);

    expect((outcome as LinkConflict).credential, same(fresh));
  });

  test('other errors fail with a friendly message', () async {
    when(
      () => user.linkWithCredential(any()),
    ).thenThrow(FirebaseAuthException(code: 'network-request-failed'));

    final outcome = await service.link(credential);

    expect(outcome, isA<LinkFailed>());
    expect((outcome as LinkFailed).message, contains('connection'));
  });

  test('no current user fails', () async {
    when(() => auth.currentUser).thenReturn(null);
    expect(await service.link(credential), isA<LinkFailed>());
  });

  test('switchTo signs in with the credential', () async {
    when(
      () => auth.signInWithCredential(any()),
    ).thenAnswer((_) async => _MockCredential());

    await service.switchTo(credential);

    verify(() => auth.signInWithCredential(credential)).called(1);
  });
}
