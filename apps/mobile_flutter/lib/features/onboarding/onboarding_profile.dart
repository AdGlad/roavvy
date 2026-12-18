import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/country_names.dart';

// M357 / ADR-199: the two answers from onboarding v3 ("Where's home?" and
// "How many countries do you think you've been to?") and the one-time flags
// for what the first scan result shows with them.
//
// Stored locally in SharedPreferences. There is no client-writable user
// profile document in Firestore yet (firestore.rules allows only the
// per-feature subcollections, and ADR-002 limits what is synced), so the
// profile is not synced; [OnboardingProfileStore] is the single place to add
// that once a profile doc exists.

/// What the user told onboarding about themselves. Both answers are optional
/// (each step can be skipped).
@immutable
class OnboardingProfile {
  const OnboardingProfile({this.homeCountry, this.firstGuess});

  static const empty = OnboardingProfile();

  /// ISO 3166-1 alpha-2 code of the user's home country, or null if skipped.
  final String? homeCountry;

  /// How many countries the user guessed they had been to (0–60, 60 meaning
  /// "60 or more"), or null if skipped.
  final int? firstGuess;

  OnboardingProfile copyWith({String? homeCountry, int? firstGuess}) =>
      OnboardingProfile(
        homeCountry: homeCountry ?? this.homeCountry,
        firstGuess: firstGuess ?? this.firstGuess,
      );

  @override
  bool operator ==(Object other) =>
      other is OnboardingProfile &&
      other.homeCountry == homeCountry &&
      other.firstGuess == firstGuess;

  @override
  int get hashCode => Object.hash(homeCountry, firstGuess);

  @override
  String toString() =>
      'OnboardingProfile(homeCountry: $homeCountry, firstGuess: $firstGuess)';
}

/// Reads and writes [OnboardingProfile] and the result's one-time flags.
class OnboardingProfileStore {
  const OnboardingProfileStore();

  static const _kHome = 'onboarding_home_country';
  static const _kGuess = 'onboarding_first_guess';
  static const _kGuessShown = 'onboarding_guess_reveal_shown';
  static const _kNotifAskShown = 'result_notification_ask_shown';

  Future<OnboardingProfile> load() async {
    final prefs = await SharedPreferences.getInstance();
    return OnboardingProfile(
      homeCountry: prefs.getString(_kHome),
      firstGuess: prefs.getInt(_kGuess),
    );
  }

  /// Sets the home country; null clears it.
  Future<void> saveHomeCountry(String? code) async {
    final prefs = await SharedPreferences.getInstance();
    if (code == null) {
      await prefs.remove(_kHome);
    } else {
      await prefs.setString(_kHome, code.toUpperCase());
    }
  }

  /// Sets the guess (clamped to 0–[kMaxCountryGuess]); null clears it.
  Future<void> saveFirstGuess(int? guess) async {
    final prefs = await SharedPreferences.getInstance();
    if (guess == null) {
      await prefs.remove(_kGuess);
    } else {
      await prefs.setInt(_kGuess, guess.clamp(0, kMaxCountryGuess));
    }
  }

  /// Returns true exactly once, the first time it is called; later calls
  /// return false. Used so the guess line appears on one result only.
  Future<bool> claimGuessReveal() => _claimOnce(_kGuessShown);

  /// Returns true exactly once: the result's notification ask.
  Future<bool> claimNotificationAsk() => _claimOnce(_kNotifAskShown);

  Future<bool> _claimOnce(String key) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(key) ?? false) return false;
    await prefs.setBool(key, true);
    return true;
  }
}

/// The store; tests may override.
final onboardingProfileStoreProvider = Provider<OnboardingProfileStore>(
  (ref) => const OnboardingProfileStore(),
);

/// The saved onboarding answers. Invalidate after writing.
final onboardingProfileProvider = FutureProvider<OnboardingProfile>((
  ref,
) async {
  try {
    return await ref.read(onboardingProfileStoreProvider).load();
  } catch (_) {
    return OnboardingProfile.empty;
  }
});

/// The device's region (e.g. "AU" from en_AU), used to suggest a home
/// country. Null when the locale has no region. Tests override it.
final deviceRegionProvider = Provider<String?>((ref) {
  final code = PlatformDispatcher.instance.locale.countryCode;
  return suggestedHomeCountry(code);
});

/// [regionCode] as a home-country suggestion: upper-cased and only when it is
/// a country Roavvy knows.
String? suggestedHomeCountry(String? regionCode) {
  if (regionCode == null || regionCode.length != 2) return null;
  final code = regionCode.toUpperCase();
  return kCountryNames.containsKey(code) ? code : null;
}

// ── Guess slider ────────────────────────────────────────────────────────────

/// The top of the guess slider; the top value reads "60+".
const kMaxCountryGuess = 60;

/// The playful label under the guess slider.
String guessLabel(int guess) {
  if (guess <= 0) return 'Not yet — the adventure starts here';
  if (guess <= 3) return 'A few stamps';
  if (guess <= 9) return 'Getting the travel bug';
  if (guess <= 19) return 'Seasoned explorer';
  if (guess <= 34) return 'Globetrotter';
  if (guess < kMaxCountryGuess) return 'World wanderer';
  return 'Your passport needs more pages';
}

/// The guess as shown: "60+" at the top of the slider.
String guessNumber(int guess) =>
    guess >= kMaxCountryGuess ? '$kMaxCountryGuess+' : '$guess';

// ── Guess reveal on the first result ────────────────────────────────────────

/// The line on the first scan result comparing the guess with what the scan
/// found, kind whichever way it went.
String guessRevealLine({required int guess, required int actual}) {
  final g = guessNumber(guess);
  final countries = actual == 1 ? 'country' : 'countries';
  final topGuess = guess >= kMaxCountryGuess;
  if (!topGuess && actual == guess) {
    return 'You guessed $g. Spot on — you’ve been to $actual!';
  }
  if (!topGuess && actual > guess) {
    return 'You guessed $g. You’ve been to $actual!';
  }
  // The guess was higher: the photos only show part of the story.
  return 'You guessed $g. Your photos found $actual $countries so far — '
      'add any trips without photos on the map.';
}
