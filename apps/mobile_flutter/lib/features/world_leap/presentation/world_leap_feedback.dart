// lib/features/world_leap/presentation/world_leap_feedback.dart

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../celebration/celebration_mode.dart';
import '../../map/country_centroids.dart';
import '../../play/game_share_card.dart';
import '../application/world_leap_state.dart';
import '../domain/models/world_leap_failure_reason.dart';
import '../domain/models/world_leap_run.dart';
import '../world_leap_config.dart';

// Gentle World Leap (M361, ADR-199): the haptics defined in
// [WorldLeapConfig] actually fire (through the celebration setting), and the
// run ends with a kind line instead of a blunt headline. `ux_v3_habit` only.

// ── Haptics ──────────────────────────────────────────────────────────────────

/// The moments that carry a haptic in [WorldLeapConfig].
enum WorldLeapHapticEvent {
  pull(WorldLeapConfig.hapticPullDurationMs),
  release(WorldLeapConfig.hapticReleaseDurationMs),
  landing(WorldLeapConfig.hapticLandingDurationMs),
  heritage(WorldLeapConfig.hapticHeritageDurationMs),
  failure(WorldLeapConfig.hapticFailureDurationMs);

  const WorldLeapHapticEvent(this.durationMs);

  /// The configured vibration length. iOS has no timed vibration, so the
  /// length picks an impact strength ([hapticStrengthFor]).
  final int durationMs;
}

/// Impact strengths Flutter's [HapticFeedback] offers.
enum HapticStrength { selection, light, medium, heavy }

/// The strength for [event] under [mode], or null for none.
///
/// Length → strength: ≤ 30 ms selection, ≤ 60 light, ≤ 100 medium, longer
/// heavy. A miss is never heavy (playing counts, no punishment). Calm caps
/// every haptic at light; Off fires none.
HapticStrength? hapticStrengthFor(
  WorldLeapHapticEvent event,
  CelebrationMode mode,
) {
  if (!mode.haptics) return null;
  final ms = event.durationMs;
  var s =
      ms <= 30
          ? HapticStrength.selection
          : ms <= 60
          ? HapticStrength.light
          : ms <= 100
          ? HapticStrength.medium
          : HapticStrength.heavy;
  if (event == WorldLeapHapticEvent.failure && s == HapticStrength.heavy) {
    s = HapticStrength.medium;
  }
  if (mode == CelebrationMode.calm && s.index > HapticStrength.light.index) {
    s = HapticStrength.light;
  }
  return s;
}

/// Fires one haptic. Swappable in tests.
typedef HapticSink = void Function(HapticStrength strength);

void systemHaptic(HapticStrength strength) {
  switch (strength) {
    case HapticStrength.selection:
      HapticFeedback.selectionClick();
    case HapticStrength.light:
      HapticFeedback.lightImpact();
    case HapticStrength.medium:
      HapticFeedback.mediumImpact();
    case HapticStrength.heavy:
      HapticFeedback.heavyImpact();
  }
}

/// Turns controller states and slingshot pulls into haptics.
class WorldLeapHapticsDriver {
  WorldLeapHapticsDriver({
    required this.enabled,
    required this.mode,
    this.sink = systemHaptic,
  });

  /// `ux_v3_habit`; read on every event so a flag change applies at once.
  final bool Function() enabled;
  final CelebrationMode Function() mode;
  final HapticSink sink;

  WorldLeapState? _prev;
  int _pullStep = 0;

  /// Call on every controller notification.
  void onState(WorldLeapState state) {
    final prev = _prev;
    _prev = state;
    if (prev != null && prev.runtimeType == state.runtimeType) return;
    switch (state) {
      case WorldLeapStateLaunching():
        _pullStep = 0;
        _fire(WorldLeapHapticEvent.release);
      case WorldLeapStateLanded(:final lastLaunch):
        _fire(
          lastLaunch.scoreBreakdown.hasHeritageBonus
              ? WorldLeapHapticEvent.heritage
              : WorldLeapHapticEvent.landing,
        );
      case WorldLeapStateFailed():
        // Only a miss during play, not a finished run reopened.
        if (prev is WorldLeapStateLaunching || prev is WorldLeapStateAiming) {
          _fire(WorldLeapHapticEvent.failure);
        }
      case WorldLeapStateAiming():
        _pullStep = 0;
      default:
        break;
    }
  }

  /// Call when the slingshot pull changes: one tick per quarter of power.
  void onAim(double? power) {
    if (power == null) {
      _pullStep = 0;
      return;
    }
    final step = (power * 4).floor().clamp(0, 4);
    if (step > _pullStep) _fire(WorldLeapHapticEvent.pull);
    _pullStep = step;
  }

  void _fire(WorldLeapHapticEvent event) {
    try {
      if (!enabled()) return;
      final s = hapticStrengthFor(event, mode());
      if (s != null) sink(s);
    } catch (_) {
      // Haptics are decoration.
    }
  }
}

// ── Copy ─────────────────────────────────────────────────────────────────────

/// "7 hops" / "1 hop".
String hopsLabel(int n) => '$n hop${n == 1 ? '' : 's'}';

/// True when [run] is the week's best ([weekBest] is the best score this
/// week, which already includes this run once it is recorded).
bool isWeekBestRun(WorldLeapRun run, int? weekBest) =>
    weekBest != null && run.totalScore > 0 && run.totalScore >= weekBest;

/// The kind end line, e.g. "Splash! 7 hops, your best this week".
String worldLeapKindHeadline(WorldLeapRun run, {int? weekBest}) {
  final lead = switch (run.failureReason) {
    WorldLeapFailureReason.water => 'Splash!',
    WorldLeapFailureReason.repeatCountry => 'Been there already!',
    WorldLeapFailureReason.sameCountry => 'Almost took off!',
    WorldLeapFailureReason.invalidDestination => 'Off the map!',
    WorldLeapFailureReason.wrongCountry => 'Nice try!',
    WorldLeapFailureReason.timeout => "Time's up!",
    null => 'Well played!',
  };
  final hops = hopsLabel(run.countryCount);
  return isWeekBestRun(run, weekBest)
      ? '$lead $hops, your best this week'
      : '$lead $hops';
}

/// The text share for messages, with the kind line instead of "Ended: …".
String worldLeapKindShareText(WorldLeapRun run, {int? weekBest}) {
  final sb = StringBuffer();
  sb.writeln('🌍 World Leap — ${run.date}');
  sb.writeln(worldLeapKindHeadline(run, weekBest: weekBest));
  sb.writeln('Score: ${run.totalScore}');
  if (run.longestLaunchKm > 0) {
    sb.writeln('Longest launch: ${run.longestLaunchKm.toStringAsFixed(0)} km');
  }
  sb.writeln('\nPlayed on Roavvy 🦘');
  return sb.toString();
}

/// The image card's data for [run].
WorldLeapCardData worldLeapCardData(WorldLeapRun run, {int? weekBest}) {
  final parsed = DateTime.tryParse(run.date);
  return WorldLeapCardData(
    dateLabel:
        parsed == null ? run.date : DateFormat('d MMMM yyyy').format(parsed),
    headline: worldLeapKindHeadline(run, weekBest: weekBest),
    hops: run.countryCount,
    score: run.totalScore,
    route: [
      if (kCountryCentroids[run.startCountryCode] case final c?) c,
      for (final l in run.launches) (l.landingLat, l.landingLon),
    ],
    weekBest: weekBest,
    isWeekBest: isWeekBestRun(run, weekBest),
  );
}
