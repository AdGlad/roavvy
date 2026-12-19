import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../celebration/celebration_mode.dart';

/// Placeholder "stamp" for the new-find beat: an existing short app sound
/// (0.13 s). The plan asks for a dedicated licensed asset under 0.3 s; swap
/// the path when the owner supplies one. Never generated.
const kJourneyStampSound = 'audio/wl_click.mp3';

/// Plays a short sound asset. Overridable in tests.
typedef JourneySoundPlayer = Future<void> Function(String asset);

/// Plays [asset] through an ambient audio session, so the beat respects the
/// iOS silent switch and mixes with other audio, then restores the app's
/// default playback session (main.dart) for the existing celebrations.
Future<void> playAmbientSound(String asset) async {
  final player = AudioPlayer();
  try {
    await player.setAudioContext(
      AudioContext(
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.ambient,
          options: const {AVAudioSessionOptions.mixWithOthers},
        ),
      ),
    );
    await player.play(AssetSource(asset), volume: 0.6);
    await player.onPlayerComplete.first.timeout(const Duration(seconds: 2));
  } catch (_) {
    // Sound is decoration: never let it break the screen.
  } finally {
    unawaited(player.dispose());
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.playback,
            options: const {AVAudioSessionOptions.mixWithOthers},
          ),
        ),
      );
    } catch (_) {}
  }
}

final journeySoundPlayerProvider = Provider<JourneySoundPlayer>(
  (_) => playAmbientSound,
);

/// Journey haptics and sound map (M329, ADR-197), honouring the Celebrations
/// setting:
///
/// | Event | Haptic | Sound |
/// |---|---|---|
/// | Node tap | selection click | none |
/// | Achievement tap | medium impact | none |
/// | New-find beat | light impact | soft stamp (Full only) |
class JourneyFeedback {
  const JourneyFeedback({required this.mode, required this.playSound});

  final CelebrationMode mode;
  final JourneySoundPlayer playSound;

  void nodeTap() {
    if (mode.haptics) HapticFeedback.selectionClick();
  }

  void achievementTap() {
    if (mode.haptics) HapticFeedback.mediumImpact();
  }

  void newFindBeat() {
    if (mode.haptics) HapticFeedback.lightImpact();
    if (mode.sound) unawaited(playSound(kJourneyStampSound));
  }
}

final journeyFeedbackProvider = Provider<JourneyFeedback>(
  (ref) => JourneyFeedback(
    mode: ref.watch(celebrationModeProvider),
    playSound: ref.watch(journeySoundPlayerProvider),
  ),
);
