import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart' show HeritageScore;

import '../celebration/celebration_mode.dart';
import 'challenge_audio_service.dart';
import 'heritage_naming.dart';

// Gentle Heritage feedback (M361, ADR-199 principle 3 "Playing counts"):
// with `ux_v3_habit` on a wrong guess is a soft tone, a light haptic and a
// helpful line instead of a buzz and a shake, and a missed day names the site
// and says it still counts. Celebrations Full / Calm / Off and Reduce Motion
// decide what actually plays.

// ── Copy ─────────────────────────────────────────────────────────────────────

/// The helpful line after a wrong guess, e.g. "So close: 240 km north".
///
/// [direction] is the way to travel from the guess to the answer (as from
/// `cardinalDirection`).
String gentleGuessLine(double km, String direction) {
  final lead =
      km <= 250
          ? 'So close'
          : km <= 1000
          ? 'Close'
          : km <= 3000
          ? 'Getting warmer'
          : 'Keep going';
  final dist = NumberFormat.decimalPattern('en').format(km.round());
  return '$lead: $dist km $direction';
}

/// The result header on a missed day, e.g. "Today's site was Petra. It still
/// counts for your streak."
String failedDayCopy(String siteName) =>
    "Today's site was $siteName. It still counts for your streak.";

/// The one next step after a game: "See Jordan on your map".
String seeOnMapLabel(String country) => 'See $country on your map';

/// The text share for messages (kept beside the image card): the day, the
/// clue grid (or, with [stars], the star line) and, when known, the streak.
/// Spoiler-free: never names the site.
String heritageShareText({
  required int challengeNumber,
  required DateTime date,
  required int clueCount,
  int? streakDays,
  int? stars,
}) {
  final day = DateFormat('d MMMM yyyy').format(date);
  // M373 (heritage_v2): stars (shapes, not colour) replace the clue grid.
  final grid =
      stars != null
          ? '${HeritageScore.starLine(stars)} · '
              '${stars > 0 ? '$clueCount/5 clues' : 'played'}'
          : List.generate(5, (i) => i < clueCount ? '⬛' : '⬜').join();
  final streak =
      streakDays != null && streakDays > 0 ? '\n🔥 $streakDays-day streak' : '';
  // M374: with stars (heritage_v2) the one name "Heritage Daily".
  final headline = heritageShareHeadline(challengeNumber, v2: stars != null);
  return '$headline — $day\n$grid$streak';
}

/// UNESCO's page for a World Heritage site ("Learn more").
Uri heritageLearnMoreUri(String siteId) =>
    Uri.parse('https://whc.unesco.org/en/list/$siteId');

// ── Rules ────────────────────────────────────────────────────────────────────

/// What a feedback moment may do, after the celebration setting and Reduce
/// Motion have had their say.
class GentleCue {
  const GentleCue({
    required this.sound,
    required this.haptic,
    required this.motion,
  });

  /// Play a tone.
  final bool sound;

  /// Fire a light haptic.
  final bool haptic;

  /// Animate (confetti on a solve). Never a shake.
  final bool motion;

  @override
  String toString() =>
      'GentleCue(sound: $sound, haptic: $haptic, '
      'motion: $motion)';
}

/// A wrong guess: Full = soft tone + light haptic; Calm = light haptic only;
/// Off = nothing. There is no shake in any mode.
GentleCue gentleWrongGuessCue(CelebrationMode mode) =>
    GentleCue(sound: mode.sound, haptic: mode.haptics, motion: false);

/// A new clue appearing (M371 H8): the chime needs Full. Calm and Off are
/// silent (Calm has no sound anywhere); a new clue is not worth a haptic.
GentleCue gentleClueCue(CelebrationMode mode) =>
    GentleCue(sound: mode.sound, haptic: false, motion: false);

/// What VoiceOver reads for a clue card: "Clue 2 of 5: Built in the 1600s".
String clueSemanticsLabel(int number, int total, String text) =>
    'Clue $number of $total: $text';

/// What VoiceOver reads for the hot/cold chip: "Warm, 812 kilometres
/// north-east" ([direction] is where to travel from the guess).
String hotColdSemanticsLabel(String label, double km, String direction) =>
    '$label, ${km.round()} kilometres $direction';

/// The game ending. Confetti (solved only) needs Full and no Reduce Motion;
/// sound needs Full; the haptic needs Full or Calm.
GentleCue gentleResultCue(
  CelebrationMode mode, {
  required bool solved,
  required bool reduceMotion,
}) => GentleCue(
  sound: mode.sound,
  haptic: mode.haptics,
  motion: solved && mode == CelebrationMode.full && !reduceMotion,
);

// ── Output ───────────────────────────────────────────────────────────────────

/// Plays the gentle cues. Swappable in tests via [challengeFeedbackProvider].
abstract class ChallengeFeedback {
  /// Soft, low tone for a wrong guess or a missed day.
  void softTone();

  /// The solve fanfare.
  void solveTone();

  /// A light haptic tap.
  void lightHaptic();

  /// The chime for clue [clue] (1–5). Silent unless overridden.
  void clueTone(int clue) {}

  /// Plays [cue] for a newly shown clue.
  void newClue(GentleCue cue, int clue) {
    if (cue.sound) clueTone(clue);
  }

  /// Plays [cue] for a wrong guess.
  void wrongGuess(GentleCue cue) {
    if (cue.sound) softTone();
    if (cue.haptic) lightHaptic();
  }

  /// Plays [cue] for the end of a game.
  void result(GentleCue cue, {required bool solved}) {
    if (cue.sound) solved ? solveTone() : softTone();
    if (cue.haptic) lightHaptic();
  }
}

/// The real cues: synthesised tones and [HapticFeedback.lightImpact].
class AudioChallengeFeedback extends ChallengeFeedback {
  AudioChallengeFeedback() {
    _audio.preload().ignore();
  }

  final _audio = ChallengeAudioService();

  @override
  void softTone() => _audio.playSoft();

  @override
  void solveTone() => _audio.playSolve();

  @override
  void lightHaptic() => HapticFeedback.lightImpact();

  @override
  void clueTone(int clue) => _audio.playClue(clue);

  void dispose() => _audio.dispose();
}

/// The cues used by the Heritage screen (wrong guess and result with
/// `ux_v3_habit` on; the clue chime always, M371).
final challengeFeedbackProvider = Provider.autoDispose<ChallengeFeedback>((
  ref,
) {
  final f = AudioChallengeFeedback();
  ref.onDispose(f.dispose);
  return f;
});
