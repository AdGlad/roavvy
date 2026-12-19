import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

// M356 / ADR-199: "Save your map". An anonymous user links a real sign-in
// to the account they already have. Linking keeps the same Firebase UID, so
// every trip, XP point and badge stays where it is and the device-ownership
// check (`VisitRepository.ensureOwnedBy`) never wipes anything.
//
// When the sign-in already belongs to another Roavvy account, linking is
// impossible. Unlike the legacy sign-in helpers, which silently switch
// accounts (and so wipe this phone's map), this service reports a
// [LinkConflict] and the caller asks the user what to do.

/// The result of [AccountLinkService.link].
@immutable
sealed class LinkOutcome {
  const LinkOutcome();
}

/// The sign-in is now part of this account. Same UID; nothing was lost.
class LinkSucceeded extends LinkOutcome {
  const LinkSucceeded(this.uid);
  final String uid;
}

/// The user backed out of the provider's sheet.
class LinkCancelled extends LinkOutcome {
  const LinkCancelled();
}

/// The sign-in already belongs to another Roavvy account. Nothing has
/// changed yet; [credential] can be passed to [AccountLinkService.switchTo]
/// if the user chooses that account.
class LinkConflict extends LinkOutcome {
  const LinkConflict(this.credential);
  final AuthCredential credential;
}

/// Linking failed for another reason; [message] is user-facing.
class LinkFailed extends LinkOutcome {
  const LinkFailed(this.message);
  final String message;
}

/// Firebase error codes meaning "this sign-in belongs to another account".
const kLinkConflictCodes = {
  'credential-already-in-use',
  'email-already-in-use',
  'account-exists-with-different-credential',
};

/// Links credentials to the current (anonymous) user.
class AccountLinkService {
  AccountLinkService({FirebaseAuth? auth}) : _authOverride = auth;

  final FirebaseAuth? _authOverride;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  /// Links [credential] to the current user. Never signs in to a different
  /// account: a conflict is returned as [LinkConflict].
  Future<LinkOutcome> link(AuthCredential credential) async {
    final user = _auth.currentUser;
    if (user == null) {
      return const LinkFailed('Something went wrong. Try again.');
    }
    try {
      final result = await user.linkWithCredential(credential);
      return LinkSucceeded(result.user?.uid ?? user.uid);
    } on FirebaseAuthException catch (e) {
      if (kLinkConflictCodes.contains(e.code)) {
        // Firebase hands back a fresh credential for the existing account
        // (the original may be single-use, e.g. Apple's nonce).
        return LinkConflict(e.credential ?? credential);
      }
      return LinkFailed(friendlyLinkError(e.code));
    }
  }

  /// Signs in to the account that owns [credential], leaving the anonymous
  /// account. Only call this after the user chose it: the startup ownership
  /// check then replaces this phone's map with that account's map.
  Future<void> switchTo(AuthCredential credential) =>
      _auth.signInWithCredential(credential);
}

/// User-facing text for a link error code.
String friendlyLinkError(String code) => switch (code) {
  'invalid-email' => 'That email address doesn’t look right.',
  'weak-password' => 'Use a password of at least 6 characters.',
  'wrong-password' || 'invalid-credential' => 'Incorrect email or password.',
  'network-request-failed' => 'No connection. Try again when you’re online.',
  'requires-recent-login' => 'Please try again.',
  _ => 'Couldn’t save your map. Try again.',
};
