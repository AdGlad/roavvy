import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:design_forge/design_forge.dart';
import 'package:design_studio/design_studio.dart';
import 'package:design_studio/garment_mockup.dart' show inkFollowsShirt;
export 'package:design_studio/garment_mockup.dart' show inkFollowsShirt;
import 'package:flutter/foundation.dart' show immutable, kReleaseMode;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart'
    show EffectiveVisitedCountry, TripRecord;

import '../../../core/commerce/commerce_access.dart';
import '../../../core/country_names.dart';
import '../../../core/providers.dart';
import '../../studio_v2/commerce/garment_cart_request.dart';
import '../../studio_v2/host/bundle_asset_resolver.dart';
import '../../studio_v2/host/travel_context.dart';
import '../studio_v2_cart_adapter.dart';
import 'emblem_store.dart';
import 'remote_signature_packs.dart';
import 'tee_reorder.dart';

/// Signature tees: ready-made shirts for every visited country, one per
/// Signature design (M200, generalised from the torn flag).
///
/// The designs are not generated here. Each is the hero of a bundled
/// Signature pack (ADR-181) — a recipe the owner tuned and approves in the
/// Design Lab — resolved for a country by [SignatureResolver.hero]. This file
/// is the app's whole view of them: where the packs come from, which designs
/// a country gets, which shirts they can be ordered on, and how an order is
/// handed to the existing Studio V2 cart.
///
/// Every consumer sits behind the commerce seam (`CommerceEntry`), so none of
/// these providers is ever read in a commerce-off build.

/// One design a country can be ordered in: the pack it comes from and the
/// recipe that pack resolves to for that country.
typedef SignatureTee = ({SignatureRecipe pack, DesignRecipe recipe});

/// Identifies one tee: a country (ISO alpha-2, any case) and a pack id.
/// A null [packId] means the country's first (default) design.
typedef TeeKey = ({String countryCode, String? packId});

/// Where the Signature packs come from (M243): the last download from
/// Storage, else the bundled packs. Overridden in tests.
final signaturePackStoreProvider = Provider<SignaturePackStore>(
  (ref) => defaultSignaturePackStore(),
);

/// The Signature packs, or null when they cannot be read.
///
/// The last good download from Storage when there is one (M243), else the
/// bundled packs; [SignaturePackSync] reloads this when new designs arrive.
/// Drafts are loaded too; [signaturePacksProvider] drops them in release
/// builds (except for accounts the feature flag lets preview them, M247), so
/// a pack reaches everyone only once the owner approves it in the Lab; until
/// then that design simply isn't offered, and with no packs at all every tee
/// surface hides itself rather than showing a broken card.
final signatureCatalogProvider = FutureProvider<SignatureCatalog?>((ref) async {
  try {
    return await ref.read(signaturePackStoreProvider).load();
  } catch (_) {
    try {
      return await SignatureCatalog.load(
        rootBundle.loadString,
        includeDrafts: true,
      );
    } catch (_) {
      return null;
    }
  }
});

/// Keeps the Signature packs fresh (M243): checks Storage when started (app
/// start, commerce on), every [interval] while running, and on resume when
/// the last check is older than [interval]. [refresh] is also the Tees tab's
/// "Check for new designs" button.
class SignaturePackSync extends Notifier<bool> {
  /// How often to look for new designs.
  static const Duration interval = Duration(hours: 1);

  Timer? _timer;
  DateTime? _lastCheck;
  Future<PackRefreshResult>? _running;

  /// Whether a check is in flight.
  @override
  bool build() {
    ref.onDispose(() => _timer?.cancel());
    return false;
  }

  /// Starts the periodic check (idempotent) and checks now.
  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(interval, (_) => refresh());
    refresh();
  }

  /// Checks again if the last check is stale (app resumed).
  void onResume() {
    final last = _lastCheck;
    if (_timer == null) return;
    if (last == null || DateTime.now().difference(last) >= interval) {
      refresh();
    }
  }

  /// Downloads new designs, if any, and reloads the catalog when they change.
  Future<PackRefreshResult> refresh() =>
      _running ??= _refresh().whenComplete(() => _running = null);

  Future<PackRefreshResult> _refresh() async {
    state = true;
    try {
      final result = await ref.read(signaturePackStoreProvider).refresh();
      _lastCheck = DateTime.now();
      if (result.changed) ref.invalidate(signatureCatalogProvider);
      return result;
    } finally {
      state = false;
    }
  }
}

/// See [SignaturePackSync]; its state is "checking now".
final signaturePackSyncProvider = NotifierProvider<SignaturePackSync, bool>(
  SignaturePackSync.new,
);

/// The bundled packs in feed order (`index.json`). Empty while loading or
/// when unavailable.
final signaturePacksProvider = Provider<List<SignatureRecipe>>((ref) {
  final all = ref.watch(signatureCatalogProvider).valueOrNull?.packs;
  if (all == null) return const [];
  // Bundled packs skip the remote `needs` check, so a pack using an engine
  // feature this build can't draw yet is dropped here too (M312: the clip
  // detail layer is level 5).
  final packs = [
    for (final p in all)
      if (packEngineLevel(p) <= SignaturePackStore.engineLevel) p,
  ];
  if (ref.watch(showDraftDesignsProvider)) return packs;
  return [
    for (final p in packs)
      if (p.isApproved) p,
  ];
});

/// The engine level [pack] needs, by the features its base uses (mirrors
/// `FEATURE_LEVEL` in `scripts/publish-signature-packs.sh`).
int packEngineLevel(SignatureRecipe pack) {
  final json = jsonEncode(pack.base);
  if (json.contains('"detailInk"')) return 5;
  if (json.contains('{{passportTrips}}')) return 4;
  if (json.contains('"cellStyle"')) return 3;
  if (json.contains('"flagGrid"')) return 2;
  return 1;
}

/// Whether draft designs are offered: always outside release builds, and in
/// a release build to accounts the feature flag lets preview them (M247).
final showDraftDesignsProvider = Provider<bool>(
  (ref) => !kReleaseMode || ref.watch(commerceAccessProvider).previewDrafts,
);

/// Tokens a pack fills from a trip rather than from the country. A pack
/// using any of them is only offered when the traveller has a dated trip to
/// the country: its built-in defaults are sample dates, never real ones.
const Set<String> kTripTokens = {'entry', 'exit'};

/// The trip tokens for [trip]: arrival and departure as `12 MAR 24`.
Map<String, String> tripTokens(TripRecord trip) => {
  'entry': stampDate(trip.startedOn),
  'exit': stampDate(trip.endedOn),
};

const _months = [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
];

/// A passport-stamp date: `12 MAR 24`.
String stampDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} '
    '${(d.year % 100).toString().padLeft(2, '0')}';

/// The most recent trip to [countryCode] in [trips], or null.
TripRecord? latestTrip(List<TripRecord> trips, String countryCode) {
  final cc = countryCode.toLowerCase();
  TripRecord? best;
  for (final t in trips) {
    if (t.countryCode.toLowerCase() != cc) continue;
    if (best == null || t.startedOn.isAfter(best.startedOn)) best = t;
  }
  return best;
}

/// The designs [packs] give [countryCode], in pack order, as a pure function.
///
/// A pack that uses trip tokens is filled from [trip] and left out without
/// one; a pack that cannot resolve for the country is left out.
///
/// M260: [passportTrips] (a [groupPassportTrips] code for this country)
/// replaces a trip-token passport's stamps, so it stamps every trip rather
/// than only [trip].
List<SignatureTee> teesFor(
  List<SignatureRecipe> packs,
  String countryCode, {
  TripRecord? trip,
  String? passportTrips,
  Map<String, List<String>> emblems = const {},
}) {
  if (countryCode.length != 2) return const [];
  final cc = countryCode.toLowerCase();
  final out = <SignatureTee>[];
  for (final pack in packs) {
    // Two-country packs make pair tees ([teesForPair]). A many-country
    // pack is a single country's tee only when it takes a list of one
    // (Service Ribbons, M246: one ribbon).
    if (pack.isList) {
      if (!pack.accepts(1)) continue;
      try {
        out.add((pack: pack, recipe: SignatureResolver.heroList(pack, [cc])));
      } catch (_) {}
      continue;
    }
    if (!pack.isSingle) continue;
    // A symbol design (Flag Emblem, M314) only for a country with its own
    // emblem; the token's default would put another country's symbol here.
    if (pack.tokens.containsKey('symbol') && !pack.overrides.containsKey(cc)) {
      continue;
    }
    final needsTrip = pack.tokens.keys.any(kTripTokens.contains);
    if (needsTrip && trip == null) continue;
    try {
      var recipe = SignatureResolver.hero(
        pack,
        cc,
        tokens: needsTrip ? tripTokens(trip!) : const {},
      );
      final clip = recipe.clip;
      if (needsTrip && passportTrips != null && clip?.code != null) {
        recipe = recipe.copyWith(clip: clip!.copyWith(code: passportTrips));
      }
      out.add((pack: pack, recipe: recipe));
      // Flag Emblem (M315): one more tee per other emblem the country has.
      if (pack.tokens.containsKey('symbol')) {
        final current = pack.overrides[cc]?.params['clip.code'];
        for (final slug in emblems[cc] ?? const <String>[]) {
          if (slug == current) continue;
          try {
            final v = emblemVariant(pack, cc, slug);
            out.add((pack: v, recipe: SignatureResolver.hero(v, cc)));
          } catch (_) {}
        }
      }
    } catch (_) {
      // A pack that can't resolve for this country is simply not offered.
    }
  }
  return out;
}

/// Every design a country can be ordered in (any case ISO alpha-2), in pack
/// order. Empty when there are no packs.
final signatureTeesProvider = Provider.family<List<SignatureTee>, String>((
  ref,
  countryCode,
) {
  final packs = ref.watch(signaturePacksProvider);
  if (packs.isEmpty) return const [];
  // M260: a passport stamps every trip to the country within the Tees tab's
  // years (all years when none are set), oldest first — never a trip
  // outside them: a country with no trip in the years has no passport
  // design (its Tees tile is greyed out).
  final all = ref.watch(tripListProvider).valueOrNull ?? const <TripRecord>[];
  final years = ref.watch(teeYearsProvider);
  final inYears = tripsInYears(all, years);
  final trip = latestTrip(inYears, countryCode);
  final cc = countryCode.toLowerCase();
  final mine = [
    for (final t in inYears)
      if (t.countryCode.toLowerCase() == cc) t,
  ];
  return teesFor(
    packs,
    countryCode,
    trip: trip,
    emblems: ref.watch(emblemIndexProvider).valueOrNull ?? const {},
    passportTrips:
        trip == null
            ? null
            : groupPassportTrips(
              [cc],
              mine,
              // Every trip: the range they span when no years are set.
              years:
                  years ??
                  PassportYears(
                    mine.map((t) => t.startedOn.year).reduce(math.min),
                    mine.map((t) => t.startedOn.year).reduce(math.max),
                  ),
            ),
  );
});

/// One tee: the design [TeeKey.packId] gives the country, or the country's
/// default (first) design when packId is null. Null when unavailable.
final signatureTeeProvider = Provider.family<SignatureTee?, TeeKey>((ref, key) {
  final tees = ref.watch(signatureTeesProvider(key.countryCode.toUpperCase()));
  if (tees.isEmpty) return null;
  if (key.packId == null) return tees.first;
  for (final t in tees) {
    if (t.pack.id == key.packId) return t;
  }
  return null;
});

// ── Tees for several countries: pairs (M213), any count (M241) ─────────────

/// Two or more countries on one shirt, in print order: the first prints on
/// the left (or top). Upper-case ISO alpha-2. Order is part of the design
/// (ADR-185), so a group is never sorted. Two countries are a pair ([a],
/// [b]); M241 lets a group have as many as a design takes.
@immutable
class TeeGroup {
  TeeGroup(Iterable<String> codes)
    : codes = List.unmodifiable([for (final c in codes) c.toUpperCase()]) {
    assert(this.codes.length >= 2, 'a group has at least two countries');
  }

  final List<String> codes;

  /// The first country (left / top).
  String get a => codes[0];

  /// The second country.
  String get b => codes[1];

  int get length => codes.length;

  /// The countries after the first.
  List<String> get rest => codes.sublist(1);

  /// The same countries, in the other order.
  TeeGroup get reversed => TeeGroup(codes.reversed);

  /// `GR,IT,ES` — a stable id (e.g. widget keys).
  String get key => codes.join(',');

  @override
  bool operator ==(Object other) => other is TeeGroup && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => 'TeeGroup($key)';
}

/// The name the pair-tee code has always used for a [TeeGroup].
typedef TeePair = TeeGroup;

/// [a] then [b] as a group.
TeeGroup teePair(String a, String b) => TeeGroup([a, b]);

/// [first] then [rest] as a group.
TeeGroup teeGroup(String first, Iterable<String> rest) =>
    TeeGroup([first, ...rest]);

/// Identifies one group tee: the group and a pack id (null: the group's
/// first design).
typedef PairTeeKey = ({TeeGroup pair, String? packId});

/// "Greece & Italy"; "Greece, Italy & Spain".
String pairTitle(TeeGroup p) => groupTitle(p.codes);

/// [codes]' names: "Greece & Italy", "Greece, Italy & Spain".
String groupTitle(List<String> codes) {
  final names = [for (final c in codes) kCountryNames[c] ?? c];
  if (names.length < 2) return names.join();
  // A big group (a whole ribbon rack, M245) names its first three.
  if (names.length > groupTitleNames) {
    return '${names.take(3).join(', ')} & ${names.length - 3} more';
  }
  return '${names.sublist(0, names.length - 1).join(', ')} & ${names.last}';
}

/// The most countries [groupTitle] names in full.
const int groupTitleNames = 5;

/// The bundled packs for two or more countries, in feed order: two-country
/// packs, group packs (a two-country design taking any count, M237) and
/// many-country packs. Empty when there are none — and in a release build
/// until one is approved in the Lab.
final pairPacksProvider = Provider<List<SignatureRecipe>>(
  (ref) => [
    for (final p in ref.watch(signaturePacksProvider))
      if (p.isPair || (p.isList && p.maxCountries >= 2)) p,
  ],
);

/// The most countries one tee can show ([pairPacksProvider]'s largest
/// `maxCountries`); 0 without packs.
final groupMaxCountriesProvider = Provider<int>((ref) {
  var max = 0;
  for (final p in ref.watch(pairPacksProvider)) {
    final n = p.isPair ? 2 : p.maxCountries;
    if (n > max) max = n;
  }
  return max;
});

/// The designs [packs] give the group, in pack order, as a pure function.
/// Packs that don't take this many countries, or cannot resolve them, are
/// left out.
///
/// [trips] date a group passport (M251, M261): every trip to the group's
/// countries is stamped with its own dates ([groupPassportTrips]), and a
/// country without a trip gets an undated stamp (never the pack's sample
/// dates).
///
/// M260: with [scope] (the Tees tab's years), a design only shows the
/// countries in range — a two-country design needs both, a list design
/// drops the others — and a group passport gets only those countries and
/// the trips in range ([TeeYearsScope.trips], which replace [trips]).
List<SignatureTee> teesForPair(
  List<SignatureRecipe> packs,
  TeeGroup pair, {
  List<TripRecord> trips = const [],
  PassportYears? years,
  TeeYearsScope? scope,
}) {
  if (pair.codes.any((c) => c.length != 2)) return const [];
  if (pair.codes.toSet().length != pair.length) return const [];
  final codes = [for (final c in pair.codes) c.toLowerCase()];
  final shown = [
    for (final c in codes)
      if (scope == null || scope.contains(c)) c,
  ];
  final passportTrips = scope?.trips ?? trips;
  final out = <SignatureTee>[];
  for (final pack in packs) {
    if (!pack.accepts(codes.length)) continue;
    if (shown.length < 2 || !pack.accepts(shown.length)) continue;
    try {
      out.add((
        pack: pack,
        recipe:
            pack.isList
                ? SignatureResolver.heroList(
                  pack,
                  shown,
                  tokens:
                      usesPassportTrips(pack)
                          ? {
                            'passportTrips': groupPassportTrips(
                              shown,
                              passportTrips,
                              years: years,
                            ),
                          }
                          : const {},
                )
                : SignatureResolver.heroPair(pack, shown[0], shown[1]),
      ));
    } catch (_) {
      // Not offered for this pair.
    }
  }
  return out;
}

/// M257: whether [pack] stamps trip dates — a single-country passport
/// (trip tokens) or a group passport.
bool usesTripDates(SignatureRecipe pack) =>
    usesPassportTrips(pack) || pack.tokens.keys.any(kTripTokens.contains);

/// Whether a list pack draws the group's passport stamps (M251).
bool usesPassportTrips(SignatureRecipe pack) =>
    jsonEncode(pack.base).contains(SignatureRecipe.passportTripsToken);

/// The group passport's `passportTrips` (M261): **every** trip to [codes] in
/// [trips], oldest first, each an entry and an exit stamp — so
/// South Africa → Mozambique → South Africa gives six stamps. Trips to the
/// same country on the same start day are stamped once. A chosen country
/// with no trip gets one undated entry stamp, so it is never left off.
///
/// [years] (M255) keeps only the trips that started in that range; null
/// keeps them all. There is no fixed cap: the renderer (`PassportLayout`)
/// sizes every stamp alike and, only when the page would be illegible,
/// drops exits and then the oldest stamps, and reports it.
String groupPassportTrips(
  List<String> codes,
  List<TripRecord> trips, {
  PassportYears? years,
}) {
  final wanted = {for (final c in codes) c.toLowerCase()};
  final chosen = [
    for (final t in trips)
      if (wanted.contains(t.countryCode.toLowerCase()) &&
          (years == null || years.contains(t.startedOn.year)))
        t,
  ]..sort((a, b) => a.startedOn.compareTo(b.startedOn));
  final seen = <String>{};
  final stamped = [
    for (final t in chosen)
      if (seen.add(
        '${t.countryCode.toLowerCase()}:${t.startedOn.year}-'
        '${t.startedOn.month}-${t.startedOn.day}',
      ))
        t,
  ];
  final dated = {for (final t in stamped) t.countryCode.toLowerCase()};
  return [
    for (final t in stamped)
      '${t.countryCode.toLowerCase()}|${stampDate(t.startedOn)}'
          '|${stampDate(t.endedOn)}',
    for (final c in codes)
      if (!dated.contains(c.toLowerCase())) '${c.toLowerCase()}||',
  ].join(';');
}

/// Legacy (M255): `groupPassportTrips` no longer caps trips (M261). Kept
/// only so screens that still mention it compile; drop it with them.
const int kMaxPassportTrips = 12;

/// An inclusive range of trip start years for a group passport (M255).
@immutable
class PassportYears {
  const PassportYears(this.from, this.to) : assert(from <= to);

  final int from;
  final int to;

  bool contains(int year) => year >= from && year <= to;

  @override
  bool operator ==(Object other) =>
      other is PassportYears && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => from == to ? '$from' : '$from–$to';
}

/// The years a group's trips started in, oldest first (M255: the range a
/// group passport can choose from).
List<int> passportTripYears(List<String> codes, List<TripRecord> trips) {
  final wanted = {for (final c in codes) c.toLowerCase()};
  return {
      for (final t in trips)
        if (wanted.contains(t.countryCode.toLowerCase())) t.startedOn.year,
    }.toList()
    ..sort();
}

/// M257: the year range the Tees tab is showing (its dual slider); null =
/// all years. It filters the countries offered — every country grid, the
/// group chooser and its suggested journeys — and the trips the passport
/// designs stamp, so every design tells the story of those years.
final teeYearsProvider = StateProvider<PassportYears?>((ref) => null);

/// [trips] that started in [years] (all of them when null).
List<TripRecord> tripsInYears(List<TripRecord> trips, PassportYears? years) =>
    years == null
        ? trips
        : [
          for (final t in trips)
            if (years.contains(t.startedOn.year)) t,
        ];

/// M260: which countries the Tees tab's years cover. Nothing is removed for
/// being out of range — every list greys those countries out instead — and
/// every design is shaped from [inRange] and [trips].
@immutable
class TeeYearsScope {
  const TeeYearsScope({
    required this.years,
    required this.inRange,
    required this.dated,
    required this.trips,
  });

  /// The chosen years; null = all years.
  final PassportYears? years;

  /// Upper-case codes with a trip that started in [years].
  final Set<String> inRange;

  /// Upper-case codes with any trip at all (a country added by hand has
  /// none).
  final Set<String> dated;

  /// The trips that started in [years] (all of them when null).
  final List<TripRecord> trips;

  /// Whether [countryCode] (any case) is in range. Every country is, for all
  /// years — including one added by hand.
  bool contains(String countryCode) =>
      years == null || inRange.contains(countryCode.toUpperCase());

  /// Why [countryCode] is greyed out ("No trips in 2019–2022", or "No trip
  /// dates" for a country added by hand); null when it is in range.
  String? greyedCaption(String countryCode) {
    if (contains(countryCode)) return null;
    return dated.contains(countryCode.toUpperCase())
        ? 'No trips in $years'
        : 'No trip dates';
  }
}

/// [TeeYearsScope] for [trips] and [years], as a pure function.
TeeYearsScope teeYearsScope(List<TripRecord> trips, PassportYears? years) {
  final inYears = tripsInYears(trips, years);
  return TeeYearsScope(
    years: years,
    inRange: {for (final t in inYears) t.countryCode.toUpperCase()},
    dated: {for (final t in trips) t.countryCode.toUpperCase()},
    trips: inYears,
  );
}

/// M260: the Tees tab's years as a [TeeYearsScope]: which countries are in
/// range, and the trips in range.
final teeYearsScopeProvider = Provider<TeeYearsScope>(
  (ref) => teeYearsScope(
    ref.watch(tripListProvider).valueOrNull ?? const [],
    ref.watch(teeYearsProvider),
  ),
);

/// M260: [picked] without the countries [scope] greys out — the group
/// chooser drops those picks when the range narrows.
List<String> prunePicks(List<String> picked, TeeYearsScope scope) => [
  for (final c in picked)
    if (scope.contains(c)) c,
];

/// [visits] limited to countries with a trip in [years] (all when null). A
/// country added by hand, with no dated trip, only shows for all years.
List<EffectiveVisitedCountry> visitsInYears(
  List<EffectiveVisitedCountry> visits,
  List<TripRecord> trips,
  PassportYears? years,
) {
  if (years == null) return visits;
  final codes = {
    for (final t in tripsInYears(trips, years)) t.countryCode.toUpperCase(),
  };
  return [
    for (final v in visits)
      if (codes.contains(v.countryCode.toUpperCase())) v,
  ];
}

/// Every year a trip started in, oldest first: the Tees tab slider's range.
final tripYearsProvider = Provider<List<int>>((ref) {
  final trips = ref.watch(tripListProvider).valueOrNull ?? const [];
  return {for (final t in trips) t.startedOn.year}.toList()..sort();
});

/// Every design a group can be ordered in.
final signaturePairTeesProvider = Provider.family<List<SignatureTee>, TeeGroup>(
  (ref, pair) {
    final packs = ref.watch(pairPacksProvider);
    // Trips date only a group passport (M251): other groups never rebuild
    // when the trip list loads or changes — unless a year range is set.
    final dated = packs.any(
      (p) => p.isList && p.accepts(pair.length) && usesPassportTrips(p),
    );
    final years = ref.watch(teeYearsProvider);
    return teesForPair(
      packs,
      pair,
      trips:
          dated
              ? ref.watch(tripListProvider).valueOrNull ?? const []
              : const [],
      years: dated ? years : null,
      // M260: the years shape every group design, not only a passport.
      scope: years == null ? null : ref.watch(teeYearsScopeProvider),
    );
  },
);

/// One pair tee: the design [PairTeeKey.packId], or the pair's first design
/// when packId is null. Null when unavailable.
final signaturePairTeeProvider = Provider.family<SignatureTee?, PairTeeKey>((
  ref,
  key,
) {
  final tees = ref.watch(signaturePairTeesProvider(key.pair));
  if (tees.isEmpty) return null;
  if (key.packId == null) return tees.first;
  for (final t in tees) {
    if (t.pack.id == key.packId) return t;
  }
  return null;
});

/// Trips closer than this (days between one leg's end and the next leg's
/// start) are one journey: "countries visited on the same trip".
const int kJourneyGapDays = 2;

/// One journey: its countries in the order first reached (upper-case, no
/// repeats) and the ids of the trips in it.
typedef _Journey = ({List<String> countries, Set<String> tripIds});

/// [trips] grouped into journeys, oldest first: runs of trips in date order,
/// each starting no more than [gapDays] after the run so far ends.
List<_Journey> _journeys(List<TripRecord> trips, int gapDays) {
  final sorted = [...trips]..sort((x, y) => x.startedOn.compareTo(y.startedOn));
  final out = <_Journey>[];
  DateTime? end;
  for (final t in sorted) {
    final cc = t.countryCode.toUpperCase();
    if (cc.length != 2) continue;
    final joins =
        end != null && !t.startedOn.isAfter(end.add(Duration(days: gapDays)));
    if (!joins) {
      out.add((countries: <String>[], tripIds: <String>{}));
      end = t.endedOn;
    } else if (t.endedOn.isAfter(end)) {
      end = t.endedOn;
    }
    final j = out.last;
    if (!j.countries.contains(cc)) j.countries.add(cc);
    j.tripIds.add(t.id);
  }
  return out;
}

/// The traveller's journeys (see [kJourneyGapDays]), most recent first, each
/// as its countries in the order first reached.
List<List<String>> journeysFrom(
  List<TripRecord> trips, {
  int gapDays = kJourneyGapDays,
}) => [for (final j in _journeys(trips, gapDays).reversed) j.countries];

/// The pair [trip]'s journey suggests: the trip's country with the journey
/// country reached just before it (for the first leg, just after it), in
/// travel order. Null when the journey has one country.
TeePair? journeyPairFor(List<TripRecord> trips, TripRecord trip) {
  for (final j in _journeys(trips, kJourneyGapDays)) {
    if (!j.tripIds.contains(trip.id)) continue;
    final c = j.countries;
    if (c.length < 2) return null;
    final i = c.indexOf(trip.countryCode.toUpperCase());
    if (i < 0) return null;
    return i == 0 ? teePair(c[0], c[1]) : teePair(c[i - 1], c[i]);
  }
  return null;
}

/// Suggested groups, best first, as a pure function:
///  0. when a design takes three or more ([maxGroup]), each journey of three
///     or more countries as one group, most recent first, in travel order,
///     then every country in the order first visited (M245, a whole ribbon
///     rack), up to [maxGroup];
///  1. consecutive countries of each multi-country journey, most recent
///     journey first, in travel order;
///  2. the two most-visited countries (most trips; ties by photos, then by
///     name) — or, without trips, the two most recently discovered.
/// A pair is suggested once, in whichever order comes first. At most [max].
List<TeeGroup> pairSuggestions({
  required List<TripRecord> trips,
  required List<EffectiveVisitedCountry> visits,
  int max = 8,
  int maxGroup = 2,
}) {
  final out = <TeeGroup>[];
  final seen = <String>{};
  void addGroup(List<String> codes) {
    if (codes.length < 2 || out.length >= max) return;
    if (codes.toSet().length != codes.length) return;
    final k = ([...codes]..sort()).join('+');
    if (seen.add(k)) out.add(TeeGroup(codes));
  }

  void add(String a, String b) => addGroup([a, b]);

  final journeys = journeysFrom(trips);
  // M241: a journey of three or more, all on one shirt (its first
  // [maxGroup] countries when it is longer than any design takes).
  if (maxGroup >= 3) {
    for (final j in journeys) {
      if (j.length >= 3) addGroup(j.take(maxGroup).toList());
    }
    // M245: then every country, in the order first visited (a service
    // ribbon rack reads top-left first), up to what a design takes.
    final all = orderTees(visits).reversed.toList();
    if (all.length >= 3) addGroup(all.take(maxGroup).toList());
  }

  for (final j in journeys) {
    for (var i = 0; i + 1 < j.length; i++) {
      add(j[i], j[i + 1]);
    }
  }

  final tripCount = <String, int>{};
  final photos = <String, int>{};
  for (final t in trips) {
    final cc = t.countryCode.toUpperCase();
    if (cc.length != 2) continue;
    tripCount[cc] = (tripCount[cc] ?? 0) + 1;
    photos[cc] = (photos[cc] ?? 0) + t.photoCount;
  }
  final top =
      tripCount.keys.toList()..sort((x, y) {
        final c = tripCount[y]!.compareTo(tripCount[x]!);
        if (c != 0) return c;
        final p = photos[y]!.compareTo(photos[x]!);
        if (p != 0) return p;
        return (kCountryNames[x] ?? x).compareTo(kCountryNames[y] ?? y);
      });
  if (top.length >= 2) {
    add(top[0], top[1]);
  } else {
    final recent = orderTees(visits);
    if (recent.length >= 2) add(recent[0], recent[1]);
  }
  return out;
}

/// The visited countries a pair can be picked from, most recently
/// discovered first. M260: every one — the chooser greys out those outside
/// the Tees tab's years ([teeYearsScopeProvider]) rather than hiding them.
final pairCountriesProvider = Provider<List<String>>((ref) {
  final visits = ref.watch(effectiveVisitsProvider).valueOrNull ?? const [];
  return orderTees([
    for (final v in visits)
      if (v.countryCode.length == 2) v,
  ]);
});

/// True when pair tees can be offered: a pair pack exists and the traveller
/// has at least two countries.
final pairTeesAvailableProvider = Provider<bool>(
  (ref) =>
      ref.watch(pairPacksProvider).isNotEmpty &&
      ref.watch(pairCountriesProvider).length >= 2,
);

/// The traveller's suggested pairs ([pairSuggestions]).
final pairSuggestionsProvider = Provider<List<TeeGroup>>((ref) {
  // M257: journeys within the Tees tab's years.
  final years = ref.watch(teeYearsProvider);
  final trips = ref.watch(tripListProvider).valueOrNull ?? const [];
  final scope = ref.watch(teeYearsScopeProvider);
  return [
    for (final g in pairSuggestions(
      trips: tripsInYears(trips, years),
      visits: visitsInYears(
        ref.watch(effectiveVisitsProvider).valueOrNull ?? const [],
        trips,
        years,
      ),
      maxGroup: ref.watch(groupMaxCountriesProvider),
    ))
      // M260: a journey with any country outside the years is hidden.
      if (g.codes.every(scope.contains)) g,
  ];
});

/// The recipe that prints [tee] on the shirt [garmentHex] (`#RRGGBB`).
///
/// Unchanged for almost every design: the shirt colour rides beside the
/// recipe so its `recipeId` stays the one the Lab approved. Only a design
/// whose ink follows the shirt ([inkFollowsShirt]) gets the shirt written into
/// its palette, so the preview AND the print file pick the legible ink — the
/// print renderer has no other way to know the shirt.
DesignRecipe teeRecipe(SignatureTee tee, String garmentHex) {
  final r = tee.recipe;
  if (!inkFollowsShirt(r)) return r;
  final palette = r.palette ?? const Palette();
  return r.copyWith(palette: palette.copyWith(garmentColour: garmentHex));
}

/// The design a chest print defaults to (M246): the medal ribbon rack. The
/// traveller can pick any other design for the front.
const String kChestDefaultPackId = 'service_ribbons';

/// Whether [layout] prints the front on the left or right chest.
bool printsOnChest(PrintLayout layout) {
  final zone = layout.front?.zone;
  return zone == PrintZone.leftChest || zone == PrintZone.rightChest;
}

/// The chest default design among [tees], or null when it isn't offered.
SignatureTee? chestDefaultTee(List<SignatureTee> tees) {
  for (final t in tees) {
    if (t.pack.id == kChestDefaultPackId) return t;
  }
  return null;
}

/// Where [tee] prints by default: the layout its pack was approved with in
/// the Lab, else a full back print.
PrintLayout teeLayout(SignatureTee tee) =>
    PrintLayout.fromJson(tee.pack.layout);

/// M266: the tee page opens on Service Ribbons on the left chest and the
/// passport stamps on the main back print (owner, 2026-12-11).
const PrintLayout kTeePageLayout = PrintLayout(
  front: ZonePrint(PrintZone.leftChest),
  back: ZonePrint(PrintZone.fullBack),
);

/// The back's opening design (M266): the passport stamps — the group
/// design for several countries, the one-country design otherwise —
/// or null when neither is offered.
const List<String> kBackDefaultPackIds = ['passport_stamps', 'passport_stamp'];

SignatureTee? backDefaultTee(List<SignatureTee> tees) {
  for (final id in kBackDefaultPackIds) {
    for (final t in tees) {
      if (t.pack.id == id) return t;
    }
  }
  return null;
}

/// Renders tee previews. One for the whole app so every surface shares the
/// [RenderService] image cache — a design rendered on the celebration is not
/// rendered again on the country page.
///
/// Null disables rendering (tests): previews then show their placeholder.
final signatureTeeRenderServiceProvider = Provider<RenderService?>(
  (ref) => RenderService(createBundleAssetResolver()),
);

/// The long side every tee preview is rendered at. One size, so the cache is
/// shared; the raster effects are CPU-bound, so it stays modest.
const int kTeePreviewLongSide = 600;

/// The shirt colours a tee can actually be ordered in: the Studio's palette
/// minus the colours the store has no variant for.
List<(String, String)> get teeGarments => [
  for (final g in StudioController.garments)
    if (StudioV2CartAdapter.v1ColourName(g.$2) != null) g,
];

/// Every visited country that has a tee, most recently first visited first.
/// Countries with no known first visit (added by hand) follow, by name.
///
/// M260: every country, whatever the Tees tab's years — the grid greys out
/// those outside them ([teeYearsScopeProvider]) instead of hiding them.
final myTeesProvider = FutureProvider<List<String>>((ref) async {
  final packs = ref.watch(signaturePacksProvider);
  final visits = await ref.watch(effectiveVisitsProvider.future);
  if (packs.isEmpty) return const [];
  return orderTees([
    for (final v in visits)
      if (v.countryCode.length == 2) v,
  ]);
});

/// [myTeesProvider]'s order, as a pure function.
List<String> orderTees(List<EffectiveVisitedCountry> visits) {
  String name(String cc) => kCountryNames[cc.toUpperCase()] ?? cc;
  final sorted = [...visits]..sort((a, b) {
    final fa = a.firstSeen, fb = b.firstSeen;
    if (fa != null && fb != null && fa != fb) return fb.compareTo(fa);
    if (fa != null && fb == null) return -1;
    if (fa == null && fb != null) return 1;
    return name(a.countryCode).compareTo(name(b.countryCode));
  });
  final seen = <String>{};
  return [
    for (final v in sorted)
      if (seen.add(v.countryCode.toUpperCase())) v.countryCode.toUpperCase(),
  ];
}

/// The cart hand-off for a signature tee.
///
/// Built through [buildGarmentCartRequest] over a headless [StudioController]
/// rather than by filling in a [GarmentCartRequest] by hand: the cart service
/// renders the print files from the request's session ([renderPrintFiles]),
/// so a request needs a real session anyway, and going through the shared
/// builder keeps the tee on exactly the path every Studio order takes. The
/// session holds the design on both faces and is never shown or edited;
/// [layout] (default: the pack's own, [teeLayout]) decides where it prints.
///
/// The recipe is passed through untouched — for an untokenised pack its
/// `recipeId` is the one the Lab approved — so the shirt colour rides beside
/// it ([garment]) instead of being written into its palette. The exception is
/// a design whose ink follows the shirt ([teeRecipe]).
///
/// A pair tee (M213) passes the second country as [pairWith], a group tee
/// (M241) the countries after the first as [groupWith]: the title becomes
/// "Greece, Italy & Spain · (design title)" and every country's trips ride
/// along.
///
/// [frontTee] prints a different design on the front ([tee] is the back's);
/// ignored when the layout leaves the front blank.
GarmentCartRequest buildSignatureTeeCartRequest({
  required RenderService service,
  required SignatureTee tee,
  required String countryCode,
  required (String, String) garment,
  List<TripRecord> trips = const [],
  PrintLayout? layout,
  String? pairWith,
  List<String>? groupWith,
  SignatureTee? frontTee,
  GarmentKind kind = GarmentKind.tee,
}) {
  final cc = countryCode.toLowerCase();
  final others = [
    for (final o in groupWith ?? [if (pairWith != null) pairWith])
      o.toLowerCase(),
  ];
  final codes = [cc, ...others];
  final scope = '${tee.pack.id}:${codes.join('+')}';
  final recipe = teeRecipe(tee, garment.$1);
  final printLayout = layout ?? teeLayout(tee);
  // A different front design only matters when the front prints.
  final front =
      frontTee != null &&
              frontTee.pack.id != tee.pack.id &&
              printLayout.front != null
          ? frontTee
          : null;
  final mine = [
    for (final t in trips)
      if (codes.contains(t.countryCode.toLowerCase()))
        StudioV2TravelContext.tripFromRecord(t),
  ];
  final session =
      StudioController(
          generator: const LabShowcaseGenerator(),
          service: service,
          designContext:
              mine.isEmpty
                  ? DesignContext(flagCodes: codes, scopeKey: scope)
                  : DesignContext.fromTrips(mine, scopeKey: scope),
          unavailableGarments: StudioV2CartAdapter.unstockedColours,
        )
        ..setFrontFit(FrontFit.none)
        ..loadGarment(
          GarmentDesign(
            front: front == null ? recipe : teeRecipe(front, garment.$1),
            back: recipe,
            garmentColour: garment.$1,
          ),
        );
  final name =
      others.isEmpty
          ? kCountryNames[cc.toUpperCase()] ?? cc.toUpperCase()
          : groupTitle([for (final c in codes) c.toUpperCase()]);
  return buildGarmentCartRequest(
    session,
    garmentColour: garment,
    title:
        kind == GarmentKind.tee
            ? '$name · ${teeDesignsTitle(tee, front)}'
            : '$name · ${teeDesignsTitle(tee, front)} · ${kind.label}',
    layout: printLayout,
    kind: kind,
    // M235: saved with the order so it can be bought again.
    designRef: TeeReorder.designRef(
      packId: tee.pack.id,
      countryCode: countryCode,
      groupWith: others,
      frontPackId: front?.pack.id,
    ),
  );
}

/// The design name(s) of a tee: `Torn Flag`, or `Torn Flag + Stamp` (back
/// first) when the front has its own design.
String teeDesignsTitle(SignatureTee back, SignatureTee? front) =>
    front == null || front.pack.id == back.pack.id
        ? back.pack.title
        : '${back.pack.title} + ${front.pack.title}';
