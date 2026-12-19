import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How much celebrating the user wants (ADR-197 principle 6: celebrations
/// are opt-down in Settings).
///
/// - [full]: every moment the rules allow, with confetti, sound and a heavy
///   haptic. On Journey: haptics, sound and sparkles.
/// - [calm]: at most one moment, shown still (no confetti, no sound, a light
///   haptic); the rest roll into the summary. On Journey: haptics and
///   sparkles, no sound.
/// - [off]: no beats, moments or summary. The commerce offer keeps its own
///   gates and still comes last. On Journey: no haptics, sound or sparkles
///   (the gold rim and NEW chip still show, since they carry information).
///
/// Reduce Motion (MediaQuery.disableAnimations) independently removes
/// animations whatever the mode.
enum CelebrationMode { full, calm, off }

extension CelebrationModeX on CelebrationMode {
  bool get haptics => this != CelebrationMode.off;
  bool get sound => this == CelebrationMode.full;
  bool get sparkles => this != CelebrationMode.off;

  String get label => switch (this) {
    CelebrationMode.full => 'Full',
    CelebrationMode.calm => 'Calm',
    CelebrationMode.off => 'Off',
  };
}

/// Local-only store for [CelebrationMode] (M329).
class CelebrationModeStore {
  CelebrationModeStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static const kKey = 'celebration_mode_v1';

  Future<CelebrationMode> load() async {
    final name = (await _prefs()).getString(kKey);
    return CelebrationMode.values.firstWhere(
      (m) => m.name == name,
      orElse: () => CelebrationMode.full,
    );
  }

  Future<void> save(CelebrationMode mode) async =>
      (await _prefs()).setString(kKey, mode.name);
}

/// The user's celebration setting, written by Settings → Celebrations (M329)
/// and read by the celebration queue (M332) and Journey.
///
/// Synchronous: starts at [CelebrationMode.full] and switches to the stored
/// choice as soon as it loads.
final celebrationModeProvider =
    StateNotifierProvider<CelebrationModeNotifier, CelebrationMode>(
      (_) => CelebrationModeNotifier(CelebrationModeStore()),
    );

class CelebrationModeNotifier extends StateNotifier<CelebrationMode> {
  CelebrationModeNotifier(this._store) : super(CelebrationMode.full) {
    _load();
  }

  final CelebrationModeStore _store;
  bool _userSet = false;

  Future<void> _load() async {
    try {
      final stored = await _store.load();
      if (mounted && !_userSet) state = stored;
    } catch (_) {
      // Storage unavailable: keep the default.
    }
  }

  Future<void> set(CelebrationMode mode) async {
    _userSet = true;
    state = mode;
    try {
      await _store.save(mode);
    } catch (_) {
      // Keep the in-memory choice.
    }
  }
}
