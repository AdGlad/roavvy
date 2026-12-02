import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'signature_tees.dart';

/// "Wear it" — the tee offer after a new-country celebration (M222,
/// ADR-186, `docs/product/tee-workflow-v3.md`).
///
/// This file is the model: what to offer for a scan's new countries, and the
/// guard rails that decide whether to offer anything at all. The sheet is in
/// `wear_it_sheet.dart`; `CommerceEntry.maybeShowWearIt` ties them together.

// ── The offer ────────────────────────────────────────────────────────────────

/// What the sheet offers for a scan's new countries.
sealed class WearItOffer {
  const WearItOffer();

  /// Every country the offer is about, upper-case, for analytics.
  List<String> get countries;
}

/// One new country: its hero tee.
final class WearItSingle extends WearItOffer {
  const WearItSingle(this.countryCode);
  final String countryCode;
  @override
  List<String> get countries => [countryCode];
}

/// Two or more new countries with a design for all of them: that pair (or
/// group, M241), on one shirt.
final class WearItPair extends WearItOffer {
  const WearItPair(this.pair);
  final TeeGroup pair;
  @override
  List<String> get countries => pair.codes;
}

/// Several new countries without a design for all of them: pick one.
/// [countryCodes] is in scan order and every one of them has a tee. (With a
/// design for all of them, the offer is that group, [WearItPair].)
final class WearItMany extends WearItOffer {
  const WearItMany(this.countryCodes);
  final List<String> countryCodes;
  @override
  List<String> get countries => countryCodes;
}

/// The offer for [newCodes], as a pure function. Null when no new country
/// has a tee.
///
/// - one country with a tee → [WearItSingle];
/// - exactly two new countries and a two-country design for them →
///   [WearItPair] (in scan order: the first prints on the left);
/// - two without a pair design → the first one's [WearItSingle];
/// - three or more with a design for all of them (a group design, M241) →
///   [WearItPair] of the whole group, in scan order;
/// - three or more otherwise → [WearItMany] over those that have a tee (a
///   single one left over is a [WearItSingle]).
WearItOffer? wearItOfferFor(
  List<String> newCodes, {
  required bool Function(String countryCode) hasTee,
  required bool Function(TeeGroup pair) hasPairTee,
}) {
  final codes = [
    for (final c in newCodes)
      if (c.length == 2) c.toUpperCase(),
  ];
  final withTee = [
    for (final c in codes)
      if (hasTee(c)) c,
  ];
  if (codes.length == 2) {
    final pair = teePair(codes[0], codes[1]);
    if (hasPairTee(pair)) return WearItPair(pair);
    return withTee.isEmpty ? null : WearItSingle(withTee.first);
  }
  if (codes.length > 2 && codes.toSet().length == codes.length) {
    final group = TeeGroup(codes);
    if (hasPairTee(group)) return WearItPair(group);
  }
  if (withTee.isEmpty) return null;
  if (withTee.length == 1) return WearItSingle(withTee.single);
  return WearItMany(withTee);
}

/// [wearItOfferFor] against the current packs and trips.
final wearItOfferProvider = Provider.family<WearItOffer?, String>((ref, key) {
  final codes = key.isEmpty ? const <String>[] : key.split(',');
  return wearItOfferFor(
    codes,
    hasTee: (c) => ref.watch(signatureTeesProvider(c)).isNotEmpty,
    hasPairTee: (p) => ref.watch(signaturePairTeesProvider(p)).isNotEmpty,
  );
});

/// The [wearItOfferProvider] key for [codes].
String wearItKey(List<String> codes) =>
    codes.map((c) => c.toUpperCase()).join(',');

// ── Guard rails ──────────────────────────────────────────────────────────────

/// How long "Not now" keeps the sheet away.
const Duration kWearItMute = Duration(days: 7);

/// Why the sheet is (or isn't) shown. [show] is the only one that shows it.
enum WearItDecision {
  show,
  commerceOff,
  suggestionsOff,
  firstImport,
  muted,
  noTee,
}

/// Whether to show the sheet after a scan, as a pure function.
///
/// One sheet per scan is the caller's: the scan flow asks once, after the
/// celebration (`ScanSummaryScreen._pushDiscoveryOverlays`).
WearItDecision decideWearIt({
  required bool commerceOn,
  required bool suggestionsOn,
  required bool isFirstImport,
  required DateTime? mutedUntil,
  required DateTime now,
  required WearItOffer? offer,
}) {
  if (!commerceOn) return WearItDecision.commerceOff;
  if (!suggestionsOn) return WearItDecision.suggestionsOff;
  // The first import finds every country at once: a tee pitch on top of
  // that is noise. (Spec: a summary card instead — not built yet.)
  if (isFirstImport) return WearItDecision.firstImport;
  if (mutedUntil != null && now.isBefore(mutedUntil)) {
    return WearItDecision.muted;
  }
  if (offer == null) return WearItDecision.noTee;
  return WearItDecision.show;
}

// ── Persistence ──────────────────────────────────────────────────────────────

const String _kSuggestionsKey = 'wear_it.suggestions_on';
const String _kMutedUntilKey = 'wear_it.muted_until_ms';

/// The "Tee suggestions" setting and the "Not now" mute, in
/// SharedPreferences. Read through [teeSuggestionsProvider] and
/// [wearItStoreProvider]; tests seed `SharedPreferences.setMockInitialValues`.
class WearItStore {
  const WearItStore();

  Future<bool> suggestionsOn() async =>
      (await SharedPreferences.getInstance()).getBool(_kSuggestionsKey) ?? true;

  Future<void> setSuggestionsOn(bool on) async =>
      (await SharedPreferences.getInstance()).setBool(_kSuggestionsKey, on);

  Future<DateTime?> mutedUntil() async {
    final ms = (await SharedPreferences.getInstance()).getInt(_kMutedUntilKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// "Not now": no sheet until [now] + [kWearItMute].
  Future<void> muteFrom(DateTime now) async =>
      (await SharedPreferences.getInstance()).setInt(
        _kMutedUntilKey,
        now.add(kWearItMute).millisecondsSinceEpoch,
      );
}

final wearItStoreProvider = Provider<WearItStore>((ref) => const WearItStore());

/// "Tee suggestions" (Settings), default on.
class TeeSuggestionsNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => ref.read(wearItStoreProvider).suggestionsOn();

  Future<void> set(bool on) async {
    state = AsyncData(on);
    await ref.read(wearItStoreProvider).setSuggestionsOn(on);
  }
}

final teeSuggestionsProvider =
    AsyncNotifierProvider<TeeSuggestionsNotifier, bool>(
      TeeSuggestionsNotifier.new,
    );

/// The clock, so tests can pin "now".
final wearItClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

// ── Analytics ────────────────────────────────────────────────────────────────

const String kWearItShown = 'wear_it_shown';
const String kWearItOpened = 'wear_it_opened';
const String kWearItDismissed = 'wear_it_dismissed';

/// Logs a "Wear it" event. The app has no analytics backend yet, so the
/// default prints in debug builds; tests override it to capture events.
typedef WearItLogger = void Function(String event, Map<String, Object> params);

final wearItLoggerProvider = Provider<WearItLogger>(
  (ref) => (event, params) {
    if (kDebugMode) debugPrint('[wear-it] $event $params');
  },
);

/// The parameters every event carries.
Map<String, Object> wearItParams(WearItOffer offer) => {
  'kind': switch (offer) {
    WearItSingle() => 'single',
    WearItPair() => 'pair',
    WearItMany() => 'many',
  },
  'countries': offer.countries.join(','),
  'count': offer.countries.length,
};
