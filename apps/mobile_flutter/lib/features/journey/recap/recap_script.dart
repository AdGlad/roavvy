// The Year in Travel recap script (M347, ADR-198): which slides play, in
// what order, for how long, and which wait for the user.
//
// Pure Dart: no Flutter imports, so the player and the unit tests read the
// same script.

import '../model/year_in_travel.dart';

/// Every kind of recap slide. Only kinds with a renderer today are emitted
/// by [RecapScript.build]; the rest are reserved for M349–M351.
enum RecapSlideKind {
  intro,

  /// "Guess how many countries" (M349). No renderer yet.
  guess,
  firstVisits,

  /// Route map of the year (M348).
  route,
  biggestTrip,

  /// Trip of the year picker (M349). No renderer yet.
  tripOfYear,

  /// Month strip and vs-last-year numbers (M348).
  numbers,

  /// World and continent progress (M348).
  progress,
  records,
  map,
  persona,

  /// The home-year look-ahead slide (M339).
  nextYear,

  /// Next-year goal (M351): season goal, next goal, Quokka. Waits for
  /// input.
  next,

  /// Share slide (M350): pick a card, share, then Done.
  share,
}

extension RecapSlideKindX on RecapSlideKind {
  /// True for kinds the app can draw today.
  bool get hasRenderer => switch (this) {
    RecapSlideKind.intro ||
    RecapSlideKind.firstVisits ||
    RecapSlideKind.route ||
    RecapSlideKind.biggestTrip ||
    RecapSlideKind.numbers ||
    RecapSlideKind.progress ||
    RecapSlideKind.records ||
    RecapSlideKind.map ||
    RecapSlideKind.persona ||
    RecapSlideKind.nextYear ||
    RecapSlideKind.next ||
    RecapSlideKind.share => true,
    _ => false,
  };

  /// True for slides that ask before they tell: the player waits on them
  /// until they are answered or skipped.
  bool get interactive => switch (this) {
    RecapSlideKind.guess ||
    RecapSlideKind.tripOfYear ||
    RecapSlideKind.next ||
    RecapSlideKind.share => true,
    _ => false,
  };
}

/// The user's per-year recap choices (guess, trip of the year, chosen
/// photos, shared). Empty until M349 fills it from `RecapChoicesStore`.
class RecapChoices {
  const RecapChoices({this.tripOfYearId, this.pickedPhotoIds = const []});

  static const empty = RecapChoices();

  /// A trip id inside the trip-of-the-year unit (M349); null means the
  /// biggest trip. The share slide's trip card uses it as its cover (M350).
  final String? tripOfYearId;

  /// PhotoKit asset ids the user picked (M349). Only these photos may be
  /// drawn on a shared card; none picked means a flag colour field (M350).
  final List<String> pickedPhotoIds;
}

/// How long each slide plays: `recap_slide_ms` from Remote Config (default
/// 5000), with the map and route slides given 2 s more (default 7000).
class RecapTiming {
  const RecapTiming({this.slideMs = kDefaultSlideMs});

  /// [ms] when it is a sensible slide length, else the default.
  factory RecapTiming.fromRemote(int ms) => RecapTiming(
    slideMs: ms < kMinSlideMs || ms > kMaxSlideMs ? kDefaultSlideMs : ms,
  );

  static const kDefaultSlideMs = 5000;

  /// Extra time on the map and route slides.
  static const kMapExtraMs = 2000;

  /// Remote values outside this range fall back to the default.
  static const kMinSlideMs = 1500;
  static const kMaxSlideMs = 20000;

  final int slideMs;

  Duration durationOf(RecapSlideKind kind) => Duration(
    milliseconds:
        kind == RecapSlideKind.map || kind == RecapSlideKind.route
            ? slideMs + kMapExtraMs
            : slideMs,
  );

  @override
  bool operator ==(Object other) =>
      other is RecapTiming && other.slideMs == slideMs;

  @override
  int get hashCode => slideMs.hashCode;
}

/// One slide of the recap.
class RecapSlide {
  const RecapSlide({
    required this.kind,
    required this.duration,
    this.waitsForInput = false,
  });

  final RecapSlideKind kind;

  /// How long the slide plays before auto-advancing (ignored while it waits
  /// for input).
  final Duration duration;

  /// True when the player holds on this slide until it is answered or
  /// skipped.
  final bool waitsForInput;

  @override
  bool operator ==(Object other) =>
      other is RecapSlide &&
      other.kind == kind &&
      other.duration == duration &&
      other.waitsForInput == waitsForInput;

  @override
  int get hashCode => Object.hash(kind, duration, waitsForInput);

  @override
  String toString() =>
      'RecapSlide(${kind.name}, ${duration.inMilliseconds}ms'
      '${waitsForInput ? ', waits' : ''})';
}

/// Builds the ordered slide list for one year.
class RecapScript {
  const RecapScript._();

  /// The kinds for [data], in order, before filtering (M348):
  ///
  /// - travel year: intro, guess (M349), where you went, route, biggest
  ///   trip, trip of the year (M349), numbers, progress, records, persona,
  ///   next (M351), share (M350). A slide with nothing to show is left out
  ///   (no biggest trip, no stops, no continents, no records).
  /// - home year: intro, places you've been, persona (The Dreamer), next,
  ///   share (M350: everyone has something to share).
  static List<RecapSlideKind> kindsFor(
    YearInTravelData data, {
    RecapChoices choices = RecapChoices.empty,
  }) =>
      data.isHomeYear
          ? const [
            RecapSlideKind.intro,
            RecapSlideKind.map,
            RecapSlideKind.persona,
            RecapSlideKind.next,
            RecapSlideKind.share,
          ]
          : [
            RecapSlideKind.intro,
            RecapSlideKind.guess,
            RecapSlideKind.firstVisits,
            if (data.routeStops.isNotEmpty) RecapSlideKind.route,
            if (data.biggestTrip != null) RecapSlideKind.biggestTrip,
            RecapSlideKind.tripOfYear,
            RecapSlideKind.numbers,
            if (data.continentProgress.isNotEmpty) RecapSlideKind.progress,
            if (data.records.isNotEmpty) RecapSlideKind.records,
            RecapSlideKind.persona,
            RecapSlideKind.next,
            RecapSlideKind.share,
          ];

  /// The script for [data]: only kinds with a renderer, each with its
  /// duration and whether it waits for input.
  static List<RecapSlide> build(
    YearInTravelData data, {
    RecapChoices choices = RecapChoices.empty,
    RecapTiming timing = const RecapTiming(),
  }) => scriptOf(kindsFor(data, choices: choices), timing: timing);

  /// Turns [kinds] into slides, dropping kinds without a renderer.
  static List<RecapSlide> scriptOf(
    List<RecapSlideKind> kinds, {
    RecapTiming timing = const RecapTiming(),
  }) => [
    for (final k in kinds)
      if (k.hasRenderer)
        RecapSlide(
          kind: k,
          duration: timing.durationOf(k),
          waitsForInput: k.interactive,
        ),
  ];
}
