import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/notification_service.dart';
import '../../core/ux_v3_flags.dart';
import 'onboarding_profile.dart';

// M357 / ADR-199: two lines on the first scan result (`ux_v3_first_run`).
//
// - [FirstGuessLine]: "You guessed 8. You've been to 13!" when onboarding
//   recorded a guess. Shown on one result only.
// - [NotificationAskRow]: "Tell me when a memory turns one" + Turn on. This
//   replaces the cold notification prompt on the scan summary. Shown once,
//   and only while iOS has not asked yet.

const _kTeal = Color(0xFF0F6E66);
const _kGold = Color(0xFFF5B301);

/// The system notification permission, behind a seam for tests.
class NotificationPermissionGate {
  const NotificationPermissionGate({
    required this.hasRequested,
    required this.request,
  });

  /// Whether the system prompt has already been shown (granted or denied).
  final Future<bool> Function() hasRequested;

  /// Shows the system prompt. True when granted.
  final Future<bool> Function() request;
}

final notificationPermissionGateProvider = Provider<NotificationPermissionGate>(
  (ref) => NotificationPermissionGate(
    hasRequested: NotificationService.instance.hasRequestedPermission,
    request: NotificationService.instance.requestPermission,
  ),
);

/// The guess-vs-found line, shown once when a guess exists.
class FirstGuessLine extends ConsumerStatefulWidget {
  const FirstGuessLine({super.key, required this.countryCount});

  /// Countries on the map after this scan.
  final int countryCount;

  @override
  ConsumerState<FirstGuessLine> createState() => _FirstGuessLineState();
}

class _FirstGuessLineState extends ConsumerState<FirstGuessLine> {
  int? _guess;

  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    if (!ref.read(uxV3FlagsProvider).firstRun) return;
    try {
      final store = ref.read(onboardingProfileStoreProvider);
      final guess = (await store.load()).firstGuess;
      if (guess == null) return;
      if (!await store.claimGuessReveal()) return;
      if (mounted) setState(() => _guess = guess);
    } catch (e) {
      debugPrint('[onboarding] guess reveal failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final guess = _guess;
    if (guess == null) return const SizedBox.shrink();
    final line = guessRevealLine(guess: guess, actual: widget.countryCount);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        liveRegion: true,
        child: Container(
          key: const Key('first-guess-line'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _kGold.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const ExcludeSemantics(
                child: Icon(
                  Icons.emoji_events_outlined,
                  color: Color(0xFF8A6300),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  line,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The one-time notification ask on a scan result.
class NotificationAskRow extends ConsumerStatefulWidget {
  const NotificationAskRow({super.key});

  @override
  ConsumerState<NotificationAskRow> createState() => _NotificationAskRowState();
}

class _NotificationAskRowState extends ConsumerState<NotificationAskRow> {
  bool _visible = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _decide();
  }

  Future<void> _decide() async {
    if (!ref.read(uxV3FlagsProvider).firstRun) return;
    try {
      final gate = ref.read(notificationPermissionGateProvider);
      if (await gate.hasRequested()) return;
      if (!await ref
          .read(onboardingProfileStoreProvider)
          .claimNotificationAsk()) {
        return;
      }
      if (mounted) setState(() => _visible = true);
    } catch (e) {
      debugPrint('[onboarding] notification ask failed: $e');
    }
  }

  Future<void> _turnOn() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(notificationPermissionGateProvider).request();
    } catch (e) {
      debugPrint('[onboarding] notification request failed: $e');
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _visible = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        key: const Key('notification-ask'),
        children: [
          const ExcludeSemantics(
            child: Icon(Icons.notifications_none_rounded, color: _kTeal),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Tell me when a memory turns one',
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            key: const Key('notification-ask-turn-on'),
            style: TextButton.styleFrom(foregroundColor: _kTeal),
            onPressed: _busy ? null : _turnOn,
            child: const Text('Turn on'),
          ),
          IconButton(
            key: const Key('notification-ask-dismiss'),
            tooltip: 'Not now',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() => _visible = false),
          ),
        ],
      ),
    );
  }
}
