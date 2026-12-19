import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../celebration/celebration_event.dart';
import '../celebration/celebration_mode.dart';
import '../celebration/celebration_queue.dart';

// Heritage Daily result (M373, ADR-200 §4, flag `heritage_v2`): stars, copy
// per tier, the tiered celebration through the CelebrationQueue, the closing
// XP + streak beat and the "Next site in 9h 12m" countdown. Pure logic here;
// widgets live in heritage_result_widgets.dart.

// ── Copy ─────────────────────────────────────────────────────────────────────

/// The result headline for [stars]: "Expert eye! Solved on clue 2",
/// "Nicely done!", "Solved!", or the calm miss line naming [siteName].
String heritageResultHeadline({
  required int stars,
  required int cluesSeen,
  required String siteName,
}) => switch (stars) {
  >= 3 => 'Expert eye! Solved on clue $cluesSeen',
  2 => 'Nicely done!',
  1 => 'Solved!',
  _ => "Today's site was $siteName. It still counts for your streak.",
};

/// The line under the headline for 1–2 stars ("Solved on clue 4"); null for
/// 3 stars (the headline says it) and for a miss.
String? heritageResultSubline({required int stars, required int cluesSeen}) =>
    stars == 1 || stars == 2 ? 'Solved on clue $cluesSeen' : null;

/// "+10 XP", or null when nothing was awarded (capped or already awarded).
String? heritageXpLabel(int xp) => xp > 0 ? '+$xp XP' : null;

/// "Streak +1 · 5 days" when today counted for the streak; null otherwise.
String? heritageStreakLabel(HabitStreakResult? habit) {
  if (habit == null || !habit.playedToday || habit.current <= 0) return null;
  return 'Streak +1 · ${habit.current} day${habit.current == 1 ? '' : 's'}';
}

// ── Countdown ────────────────────────────────────────────────────────────────

/// Time until the next local midnight, when the next Heritage Daily opens.
///
/// [now] is an instant. Without [utcOffsetAt] the device's own time zone
/// decides (Dart's local [DateTime] handles DST, so a 23- or 25-hour day is
/// counted correctly). [utcOffsetAt] models another zone for tests: it gives
/// the zone's UTC offset at a UTC instant.
Duration timeToNextLocalMidnight(
  DateTime now, {
  Duration Function(DateTime utcInstant)? utcOffsetAt,
}) {
  if (utcOffsetAt == null) {
    final local = now.toLocal();
    final midnight = DateTime(local.year, local.month, local.day + 1);
    return midnight.difference(local);
  }
  final utc = now.toUtc();
  final wall = utc.add(utcOffsetAt(utc));
  // Next midnight as a wall-clock time, written as if it were UTC.
  final wallMidnight = DateTime.utc(wall.year, wall.month, wall.day + 1);
  // Its instant: subtract the offset in force then (two passes settle DST).
  final guess = wallMidnight.subtract(utcOffsetAt(wallMidnight));
  final instant = wallMidnight.subtract(utcOffsetAt(guess));
  return instant.difference(utc);
}

/// "Next site in 9h 12m" (minutes rounded up, so it never reads 0m).
String nextSiteLabel(Duration left) {
  if (left <= Duration.zero) return 'Next site is ready';
  final minutes = (left.inSeconds + 59) ~/ 60;
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return 'Next site in ${m}m';
  return 'Next site in ${h}h ${m}m';
}

/// What VoiceOver reads for the countdown: "Next site in 9 hours 12
/// minutes" (M374).
String nextSiteSemanticsLabel(Duration left) {
  if (left <= Duration.zero) return 'Next site is ready';
  final minutes = (left.inSeconds + 59) ~/ 60;
  final h = minutes ~/ 60;
  final m = minutes % 60;
  String unit(int n, String w) => '$n $w${n == 1 ? '' : 's'}';
  if (h == 0) return 'Next site in ${unit(m, 'minute')}';
  if (m == 0) return 'Next site in ${unit(h, 'hour')}';
  return 'Next site in ${unit(h, 'hour')} ${unit(m, 'minute')}';
}

/// "Tomorrow: somewhere in Africa" from the server's `nextRegion`; null when
/// it is missing (the teaser is hidden).
String? tomorrowTeaser(String? nextRegion) {
  final r = nextRegion?.trim();
  if (r == null || r.isEmpty) return null;
  final place = r.toLowerCase() == 'arab states' ? 'the Arab States' : r;
  return 'Tomorrow: somewhere in $place';
}

// ── Providers ────────────────────────────────────────────────────────────────

/// XP the played day really earned (M359 +10 inside the side-quest cap),
/// written when today's game is recorded. 0 when capped or already awarded.
final heritageAwardedXpProvider = StateProvider<({String date, int xp})?>(
  (_) => null,
);

/// The clock the countdown reads (tests pin it).
final heritageClockProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);

/// Days whose result already celebrated this app session, so a remounted
/// sheet never celebrates twice.
final heritageCelebratedDaysProvider = Provider<Set<String>>((_) => <String>{});

// ── Celebration ──────────────────────────────────────────────────────────────

/// How big the confetti is.
enum HeritageConfetti {
  /// 2 stars (beat).
  small,

  /// 3 stars (moment).
  large,
}

/// Haptics and sound for a Heritage result. Swappable in tests.
abstract class HeritageCelebrationOutput {
  void heavyHaptic();
  void mediumHaptic();
  void lightHaptic();

  /// `celebration.mp3`.
  void celebrationSound();
}

class DeviceHeritageCelebrationOutput implements HeritageCelebrationOutput {
  AudioPlayer? _audio;

  @override
  void heavyHaptic() => HapticFeedback.heavyImpact();

  @override
  void mediumHaptic() => HapticFeedback.mediumImpact();

  @override
  void lightHaptic() => HapticFeedback.lightImpact();

  @override
  void celebrationSound() {
    try {
      _audio ??= AudioPlayer();
      _audio!.play(AssetSource('audio/celebration.mp3')).ignore();
    } catch (_) {
      // No audio plugin or a silent device: the stars still read.
    }
  }

  void dispose() => _audio?.dispose();
}

final heritageCelebrationOutputProvider =
    Provider.autoDispose<HeritageCelebrationOutput>((ref) {
      final out = DeviceHeritageCelebrationOutput();
      ref.onDispose(out.dispose);
      return out;
    });

/// Plays a Heritage result's sequence inside the result sheet: no extra
/// screens, just haptics, sound and confetti by tier.
///
/// | Tier | Full | Calm | Off |
/// |---|---|---|---|
/// | 3★ moment | heavy haptic, `celebration.mp3`, large confetti | light haptic | none |
/// | 2★ beat | medium haptic, small confetti | medium haptic | none |
/// | 1★ beat | light haptic | light haptic | none |
/// | miss | none (no failure sound) | none | none |
///
/// Reduce Motion removes the confetti in every mode. Off never reaches here:
/// the queue plans nothing.
class HeritageCelebrationPresenter implements CelebrationPresenter {
  HeritageCelebrationPresenter({
    required this.output,
    required this.mode,
    required this.reduceMotion,
    required this.onConfetti,
  });

  final HeritageCelebrationOutput output;
  final CelebrationMode mode;
  final bool reduceMotion;
  final void Function(HeritageConfetti size) onConfetti;

  bool get _motion => mode == CelebrationMode.full && !reduceMotion;

  @override
  Future<void> showBeats(List<CelebrationBeat> beats) async {
    for (final b in beats) {
      if (b.event.type != CelebrationEventType.heritageResult) continue;
      if (!mode.haptics) continue;
      if (b.event.stars >= 2) {
        output.mediumHaptic();
        if (_motion) onConfetti(HeritageConfetti.small);
      } else {
        output.lightHaptic();
      }
    }
  }

  @override
  Future<MomentOutcome> showMoment(
    CelebrationMoment moment, {
    bool still = false,
  }) async {
    if (moment.kind != CelebrationMomentKind.heritageExpert) {
      return MomentOutcome.next;
    }
    // M374: Calm is a light haptic (CelebrationMode docs); Full stays heavy.
    if (mode == CelebrationMode.full) {
      output.heavyHaptic();
    } else if (mode.haptics) {
      output.lightHaptic();
    }
    if (!still && mode.sound) output.celebrationSound();
    if (!still && _motion) onConfetti(HeritageConfetti.large);
    return MomentOutcome.next;
  }

  @override
  Future<MomentOutcome> showSummary(List<CelebrationMoment> moments) async {
    for (final m in moments) {
      await showMoment(m, still: true);
    }
    return MomentOutcome.next;
  }

  @override
  Future<void> showCommerce() async {}
}

/// Plans and plays one Heritage result through [queue]. Uses [queue.plan]
/// (not the pending list) so it never mixes with a scan's events.
Future<void> celebrateHeritageResult({
  required CelebrationQueue queue,
  required CelebrationPresenter presenter,
  required int stars,
  required int cluesSeen,
}) async {
  final seq = queue.plan([
    CelebrationEvent.heritageResult(stars: stars, cluesSeen: cluesSeen),
  ]);
  if (!seq.hasCelebrations) return;
  await queue.play(seq, presenter);
}
