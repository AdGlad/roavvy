import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'recap_script.dart' show RecapChoices;

/// The user's Year in Travel choices, per year (M349, ADR-198 rule 4): the
/// guess, the trip of the year, the photo ids picked for cards and whether
/// the recap was shared.
///
/// Local only (shared_preferences), like `JourneySeenStore`. Never synced:
/// photo ids are opaque PhotoKit ids and never leave the device.
class RecapChoicesStore {
  RecapChoicesStore({Future<SharedPreferences> Function()? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _prefs;

  static String keyFor(int year) => 'recap_choices_v1_$year';

  /// The choices for [year]; empty when none are stored or they can't be
  /// read.
  Future<RecapChoices> load(int year) async {
    try {
      final raw = (await _prefs()).getString(keyFor(year));
      if (raw == null) return RecapChoices.empty;
      final json = jsonDecode(raw);
      return json is Map<String, Object?>
          ? RecapChoices.fromJson(json)
          : RecapChoices.empty;
    } catch (_) {
      return RecapChoices.empty;
    }
  }

  Future<void> save(int year, RecapChoices choices) async {
    try {
      await (await _prefs()).setString(
        keyFor(year),
        jsonEncode(choices.toJson()),
      );
    } catch (_) {
      // Choices are a nicety: a failed write never breaks the story.
    }
  }
}

final recapChoicesStoreProvider = Provider<RecapChoicesStore>(
  (_) => RecapChoicesStore(),
);

/// One year's choices: loads from [RecapChoicesStore], and each change is
/// saved straight back.
class RecapChoicesNotifier extends FamilyAsyncNotifier<RecapChoices, int> {
  @override
  Future<RecapChoices> build(int year) =>
      ref.read(recapChoicesStoreProvider).load(year);

  Future<void> _update(RecapChoices Function(RecapChoices) change) async {
    final current = state.valueOrNull ?? await future;
    final next = change(current);
    state = AsyncData(next);
    await ref.read(recapChoicesStoreProvider).save(arg, next);
  }

  Future<void> setGuess(int guess) => _update((c) => c.copyWith(guess: guess));

  Future<void> setTripOfYear(String unitId) =>
      _update((c) => c.copyWith(tripOfYearId: unitId));

  Future<void> setPickedPhotos(List<String> ids) =>
      _update((c) => c.copyWith(pickedPhotoIds: ids));

  Future<void> markShared() => _update((c) => c.copyWith(shared: true));
}

final recapChoicesProvider =
    AsyncNotifierProvider.family<RecapChoicesNotifier, RecapChoices, int>(
      RecapChoicesNotifier.new,
    );
