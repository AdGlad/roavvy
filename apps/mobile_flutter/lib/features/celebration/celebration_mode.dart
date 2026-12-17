import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How much celebrating the user wants (ADR-197 principle 6: celebrations
/// are opt-down in Settings).
///
/// - [full]: every moment the rules allow, with confetti, sound and a heavy
///   haptic.
/// - [calm]: at most one moment, shown still (no confetti, no sound, a light
///   haptic); the rest roll into the summary.
/// - [off]: no beats, moments or summary. The commerce offer keeps its own
///   gates and still comes last.
enum CelebrationMode { full, calm, off }

/// The user's celebration setting.
///
/// TODO(M329): unify with the Settings "Celebrations Full / Calm / Off"
/// control when it lands; until then this defaults to [CelebrationMode.full]
/// and nothing writes it.
final celebrationModeProvider = StateProvider<CelebrationMode>(
  (_) => CelebrationMode.full,
);
