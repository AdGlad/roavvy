// M361 — gentle Heritage feedback: copy, celebration-mode rules, cue output.

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_flutter/features/celebration/celebration_mode.dart';
import 'package:mobile_flutter/features/challenge/gentle_feedback.dart';

class RecordingFeedback extends ChallengeFeedback {
  final calls = <String>[];

  @override
  void softTone() => calls.add('soft');

  @override
  void solveTone() => calls.add('solve');

  @override
  void lightHaptic() => calls.add('haptic');
}

void main() {
  group('copy', () {
    test('helpful line after a wrong guess', () {
      expect(gentleGuessLine(240, 'north'), 'So close: 240 km north');
      expect(gentleGuessLine(800.4, 'east'), 'Close: 800 km east');
      expect(
        gentleGuessLine(2500, 'south-west'),
        'Getting warmer: 2,500 km south-west',
      );
      expect(gentleGuessLine(9100, 'west'), 'Keep going: 9,100 km west');
    });

    test('missed day names the site and says it counts', () {
      expect(
        failedDayCopy('Petra'),
        "Today's site was Petra. It still counts for your streak.",
      );
    });

    test('next step and learn more', () {
      expect(seeOnMapLabel('Jordan'), 'See Jordan on your map');
      expect(
        heritageLearnMoreUri('326').toString(),
        'https://whc.unesco.org/en/list/326',
      );
    });

    test('text share keeps the grid and adds the streak', () {
      final text = heritageShareText(
        challengeNumber: 202,
        date: DateTime(2026, 12, 19),
        clueCount: 2,
        streakDays: 6,
      );
      expect(
        text,
        'Roavvy Daily #202 — 19 December 2026\n⬛⬛⬜⬜⬜\n🔥 6-day streak',
      );
      expect(
        heritageShareText(
          challengeNumber: 1,
          date: DateTime(2026, 6, 1),
          clueCount: 5,
        ),
        isNot(contains('streak')),
      );
    });
  });

  group('wrong guess per celebration mode', () {
    test('Full: soft tone + light haptic, never a shake', () {
      final cue = gentleWrongGuessCue(CelebrationMode.full);
      expect((cue.sound, cue.haptic, cue.motion), (true, true, false));
      final f = RecordingFeedback()..wrongGuess(cue);
      expect(f.calls, ['soft', 'haptic']);
    });

    test('Calm: light haptic only', () {
      final f =
          RecordingFeedback()
            ..wrongGuess(gentleWrongGuessCue(CelebrationMode.calm));
      expect(f.calls, ['haptic']);
    });

    test('Off: nothing', () {
      final f =
          RecordingFeedback()
            ..wrongGuess(gentleWrongGuessCue(CelebrationMode.off));
      expect(f.calls, isEmpty);
    });
  });

  group('result per celebration mode', () {
    test('Full solve: fanfare, haptic, confetti', () {
      final cue = gentleResultCue(
        CelebrationMode.full,
        solved: true,
        reduceMotion: false,
      );
      expect(cue.motion, isTrue);
      final f = RecordingFeedback()..result(cue, solved: true);
      expect(f.calls, ['solve', 'haptic']);
    });

    test('Full miss: soft tone, no confetti', () {
      final cue = gentleResultCue(
        CelebrationMode.full,
        solved: false,
        reduceMotion: false,
      );
      expect(cue.motion, isFalse);
      final f = RecordingFeedback()..result(cue, solved: false);
      expect(f.calls, ['soft', 'haptic']);
    });

    test('Reduce Motion: no confetti even on Full', () {
      expect(
        gentleResultCue(
          CelebrationMode.full,
          solved: true,
          reduceMotion: true,
        ).motion,
        isFalse,
      );
    });

    test('Calm: haptic only, still', () {
      final cue = gentleResultCue(
        CelebrationMode.calm,
        solved: true,
        reduceMotion: false,
      );
      expect(cue.motion, isFalse);
      final f = RecordingFeedback()..result(cue, solved: true);
      expect(f.calls, ['haptic']);
    });

    test('Off: nothing', () {
      final f =
          RecordingFeedback()..result(
            gentleResultCue(
              CelebrationMode.off,
              solved: true,
              reduceMotion: false,
            ),
            solved: true,
          );
      expect(f.calls, isEmpty);
    });
  });
}
