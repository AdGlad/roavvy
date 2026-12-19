import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import '../../data/firestore_sync_service.dart';
import 'account_link_service.dart';
import 'apple_sign_in.dart' as apple;
import 'google_sign_in.dart' as google;
import 'save_your_map_rules.dart';

// M356 / ADR-199: "Save your map". An anonymous user keeps their map safe by
// linking Apple, Google or email to the account they already have.
//
// Pieces, all reusable:
// - [SaveYourMapCard]: the card ("Keep your map safe and on all your
//   devices"). The You tab (M365) can place it directly.
// - [SaveYourMapResultPrompt]: the card on a scan result, gated by the
//   `ux_v3_first_run` flag, the user being anonymous and the frequency rules
//   (max 3, only after a new country). M358 places it on the new result.
// - [showSaveYourMapSheet]: the sheet with the sign-in choices; also used by
//   the cart checkout and the Map menu.

const _kTeal = Color(0xFF0F6E66);

// ── Providers ──────────────────────────────────────────────────────────────

/// The signed-in user, updated on link as well as sign-in/out
/// (`authStateChanges` does not fire when an anonymous user links).
final userChangesProvider = StreamProvider<User?>((ref) {
  try {
    return FirebaseAuth.instance.userChanges();
  } on FirebaseException {
    return Stream.value(null);
  }
});

/// Whether the current user is anonymous (no Apple/Google/email yet).
final isAnonymousUserProvider = Provider<bool>(
  (ref) => ref.watch(userChangesProvider).valueOrNull?.isAnonymous ?? false,
);

/// The link service; tests override it with one over a mock auth.
final accountLinkServiceProvider = Provider<AccountLinkService>(
  (ref) => AccountLinkService(),
);

/// Where the prompt's counters live; tests may override.
final saveYourMapPromptStoreProvider = Provider<SaveYourMapPromptStore>(
  (ref) => const SaveYourMapPromptStore(),
);

/// Produces the provider credentials for the sheet. Tests override it so no
/// native sign-in sheet is needed.
class SaveMapCredentials {
  const SaveMapCredentials({
    this.appleCredential = apple.appleAuthCredential,
    this.googleCredential = google.googleAuthCredential,
    this.appleAvailable,
  });

  /// Throws [SignInWithAppleAuthorizationException] on cancel.
  final Future<AuthCredential> Function() appleCredential;

  /// Null on cancel.
  final Future<AuthCredential?> Function() googleCredential;

  /// Overrides `isAppleSignInAvailable` (tests).
  final bool? appleAvailable;

  bool get isAppleAvailable => appleAvailable ?? apple.isAppleSignInAvailable;
}

final saveMapCredentialsProvider = Provider<SaveMapCredentials>(
  (ref) => const SaveMapCredentials(),
);

/// Pushes this account's local data to Firestore after a successful link.
/// Fire-and-forget; tests override it with a no-op.
final saveMapFlushProvider = Provider<Future<void> Function(String uid)>((ref) {
  return (uid) => FirestoreSyncService().flushDirty(
    uid,
    ref.read(visitRepositoryProvider),
    achievementRepo: ref.read(achievementRepositoryProvider),
    tripRepo: ref.read(tripRepositoryProvider),
  );
});

// ── Sheet ──────────────────────────────────────────────────────────────────

/// How the Save your map sheet ended.
enum SaveMapResult {
  /// The sign-in was linked: same account, nothing lost.
  linked,

  /// The user chose to switch to an existing account (this phone's map is
  /// replaced by that account's).
  switched,

  /// Closed without saving.
  dismissed,
}

/// Opens the Save your map sheet. [reason] replaces the default body line
/// (e.g. the cart explains why an account helps with orders).
Future<SaveMapResult> showSaveYourMapSheet(
  BuildContext context, {
  String? reason,
}) async {
  final result = await showModalBottomSheet<SaveMapResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SaveYourMapSheet(reason: reason),
  );
  return result ?? SaveMapResult.dismissed;
}

/// The sheet's content: Apple / Google, email on a second step.
class SaveYourMapSheet extends ConsumerStatefulWidget {
  const SaveYourMapSheet({super.key, this.reason});

  final String? reason;

  @override
  ConsumerState<SaveYourMapSheet> createState() => _SaveYourMapSheetState();
}

class _SaveYourMapSheetState extends ConsumerState<SaveYourMapSheet> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _showEmail = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run(Future<AuthCredential?> Function() getCredential) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final AuthCredential? credential;
      try {
        credential = await getCredential();
      } on SignInWithAppleAuthorizationException catch (e) {
        if (e.code == AuthorizationErrorCode.canceled) return;
        rethrow;
      }
      if (credential == null) return; // cancelled
      final service = ref.read(accountLinkServiceProvider);
      final outcome = await service.link(credential);
      if (!mounted) return;
      switch (outcome) {
        case LinkSucceeded(:final uid):
          unawaited(_flush(uid));
          ref.invalidate(userChangesProvider);
          final messenger = ScaffoldMessenger.maybeOf(context);
          Navigator.of(context).pop(SaveMapResult.linked);
          messenger?.showSnackBar(
            const SnackBar(content: Text('Your map is saved')),
          );
        case LinkCancelled():
          break;
        case LinkFailed(:final message):
          setState(() => _error = message);
        case LinkConflict(:final credential):
          setState(() => _busy = false);
          final choice = await showLinkConflictDialog(context);
          if (!mounted) return;
          if (choice == LinkConflictChoice.switchAccount) {
            setState(() => _busy = true);
            await service.switchTo(credential);
            if (mounted) Navigator.of(context).pop(SaveMapResult.switched);
          }
      }
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              _error =
                  e is FirebaseAuthException
                      ? friendlyLinkError(e.code)
                      : 'Couldn’t save your map. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _flush(String uid) async {
    try {
      await ref.read(saveMapFlushProvider)(uid);
    } catch (e) {
      debugPrint('[save-map] flush after link failed: $e');
    }
  }

  void _submitEmail() {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Enter your email and a password.');
      return;
    }
    _run(
      () async =>
          EmailAuthProvider.credential(email: email, password: password),
    );
  }

  @override
  Widget build(BuildContext context) {
    final creds = ref.watch(saveMapCredentialsProvider);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Save your map',
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              widget.reason ?? 'Keep your map safe and on all your devices.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
              Text(
                _error!,
                key: const Key('save-map-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_showEmail) ...[
              TextField(
                key: const Key('save-map-email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('save-map-password'),
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('save-map-email-submit'),
                style: _primaryStyle,
                onPressed: _submitEmail,
                child: const Text('Save my map'),
              ),
              TextButton(
                onPressed: () => setState(() => _showEmail = false),
                child: const Text('Back'),
              ),
            ] else ...[
              if (creds.isAppleAvailable) ...[
                FilledButton.icon(
                  key: const Key('save-map-apple'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: const Icon(Icons.apple),
                  label: const Text('Continue with Apple'),
                  onPressed: () => _run(creds.appleCredential),
                ),
                const SizedBox(height: 10),
              ],
              OutlinedButton.icon(
                key: const Key('save-map-google'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: const Icon(Icons.g_mobiledata, size: 28),
                label: const Text('Continue with Google'),
                onPressed: () => _run(creds.googleCredential),
              ),
              const SizedBox(height: 4),
              TextButton(
                key: const Key('save-map-use-email'),
                onPressed:
                    () => setState(() {
                      _showEmail = true;
                      _error = null;
                    }),
                child: const Text('Use email instead'),
              ),
              TextButton(
                key: const Key('save-map-not-now'),
                onPressed:
                    () => Navigator.of(context).pop(SaveMapResult.dismissed),
                child: const Text('Not now'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final _primaryStyle = FilledButton.styleFrom(
  backgroundColor: _kTeal,
  foregroundColor: Colors.white,
  minimumSize: const Size.fromHeight(50),
);

// ── Conflict choice ────────────────────────────────────────────────────────

enum LinkConflictChoice { keepThisMap, switchAccount }

/// Asks what to do when the chosen sign-in already has a Roavvy account.
/// Defaults to keeping this map; switching is never silent.
Future<LinkConflictChoice> showLinkConflictDialog(BuildContext context) async {
  final choice = await showDialog<LinkConflictChoice>(
    context: context,
    builder:
        (context) => AlertDialog(
          key: const Key('save-map-conflict'),
          title: const Text('That account already has a map'),
          content: const Text(
            'You can keep using the map on this phone, or switch to the '
            'account you signed in with. If you switch, this phone shows '
            'that account’s map instead, and the countries found here '
            'are not added to it.',
          ),
          actions: [
            TextButton(
              key: const Key('save-map-conflict-switch'),
              onPressed:
                  () => Navigator.of(
                    context,
                  ).pop(LinkConflictChoice.switchAccount),
              child: const Text('Switch to that account'),
            ),
            FilledButton(
              key: const Key('save-map-conflict-keep'),
              style: FilledButton.styleFrom(backgroundColor: _kTeal),
              onPressed:
                  () =>
                      Navigator.of(context).pop(LinkConflictChoice.keepThisMap),
              child: const Text('Keep this map'),
            ),
          ],
        ),
  );
  return choice ?? LinkConflictChoice.keepThisMap;
}

// ── Card ───────────────────────────────────────────────────────────────────

/// The Save your map card. [onDismiss] null hides the close button (e.g. a
/// permanent row in You).
class SaveYourMapCard extends ConsumerWidget {
  const SaveYourMapCard({super.key, this.onDismiss, this.onResult});

  final VoidCallback? onDismiss;

  /// Called with the sheet's result.
  final ValueChanged<SaveMapResult>? onResult;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: const Key('save-your-map-card'),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_done_outlined, color: _kTeal),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Save your map',
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Keep your map safe and on all your devices',
                  style: text.bodySmall?.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
          TextButton(
            key: const Key('save-your-map-open'),
            style: TextButton.styleFrom(foregroundColor: _kTeal),
            onPressed: () async {
              final result = await showSaveYourMapSheet(context);
              onResult?.call(result);
            },
            child: const Text('Save'),
          ),
          if (onDismiss != null)
            IconButton(
              key: const Key('save-your-map-dismiss'),
              tooltip: 'Not now',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 18),
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}

/// The card on a scan result. Shows only with `ux_v3_first_run` on, for an
/// anonymous user, and when the frequency rules allow it (max 3, only after
/// a new country). Renders nothing otherwise.
class SaveYourMapResultPrompt extends ConsumerStatefulWidget {
  const SaveYourMapResultPrompt({
    super.key,
    required this.countryCount,
    this.padding = const EdgeInsets.only(top: 12),
  });

  /// Visited countries after this scan.
  final int countryCount;
  final EdgeInsetsGeometry padding;

  @override
  ConsumerState<SaveYourMapResultPrompt> createState() =>
      _SaveYourMapResultPromptState();
}

class _SaveYourMapResultPromptState
    extends ConsumerState<SaveYourMapResultPrompt> {
  bool _visible = false;
  bool _decided = false;

  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    if (!ref.read(uxV3FlagsProvider).firstRun) return;
    if (!ref.read(isAnonymousUserProvider)) return;
    try {
      final show = await ref
          .read(saveYourMapPromptStoreProvider)
          .claimShowing(countryCount: widget.countryCount, isAnonymous: true);
      if (mounted) {
        setState(() {
          _visible = show;
          _decided = true;
        });
      }
    } catch (e) {
      debugPrint('[save-map] prompt rules failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Hide the moment the user links (or switches) elsewhere.
    final anonymous = ref.watch(isAnonymousUserProvider);
    if (!_decided || !_visible || !anonymous) return const SizedBox.shrink();
    return Padding(
      padding: widget.padding,
      child: SaveYourMapCard(
        onDismiss: () => setState(() => _visible = false),
        onResult: (r) {
          if (r != SaveMapResult.dismissed && mounted) {
            setState(() => _visible = false);
          }
        },
      ),
    );
  }
}

// ── Other entry points ─────────────────────────────────────────────────────

/// Cart checkout (existing rule unchanged: any signed-in account may check
/// out). With `ux_v3_first_run` on, an anonymous buyer is first offered the
/// Save your map sheet so the order stays with an account they can recover;
/// "Not now" continues. Returns false when checkout should stop (the user
/// switched to another account, whose cart is different).
Future<bool> offerSaveYourMapBeforeCheckout(
  BuildContext context,
  WidgetRef ref,
) async {
  if (!ref.read(uxV3FlagsProvider).firstRun) return true;
  if (!ref.read(isAnonymousUserProvider)) return true;
  final result = await showSaveYourMapSheet(
    context,
    reason:
        'Save your map to keep your orders and map safe and on all your '
        'devices.',
  );
  return result != SaveMapResult.switched;
}

/// Sign-out for an anonymous user deletes their only copy of the map. With
/// `ux_v3_first_run` on, ask first and offer Save your map. Returns true when
/// sign-out should go ahead.
Future<bool> confirmSignOutIfAnonymous(
  BuildContext context,
  WidgetRef ref,
) async {
  if (!ref.read(uxV3FlagsProvider).firstRun) return true;
  if (!ref.read(isAnonymousUserProvider)) return true;
  final choice = await showDialog<String>(
    context: context,
    builder:
        (context) => AlertDialog(
          key: const Key('anon-sign-out-confirm'),
          title: const Text('Your map isn’t saved yet'),
          content: const Text(
            'Signing out deletes the map on this phone. Save your map first '
            'to keep it.',
          ),
          actions: [
            TextButton(
              key: const Key('anon-sign-out-anyway'),
              onPressed: () => Navigator.of(context).pop('out'),
              child: const Text('Sign out and delete'),
            ),
            FilledButton(
              key: const Key('anon-sign-out-save'),
              style: FilledButton.styleFrom(backgroundColor: _kTeal),
              onPressed: () => Navigator.of(context).pop('save'),
              child: const Text('Save your map'),
            ),
          ],
        ),
  );
  if (choice == 'save' && context.mounted) {
    await showSaveYourMapSheet(context);
    return false;
  }
  return choice == 'out';
}
