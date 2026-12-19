import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/app_analytics.dart';
import 'celebration_event.dart';
import 'celebration_mode.dart';
import 'celebration_rules.dart';

/// What the user did on a full-screen moment.
enum MomentOutcome {
  /// Continue (or Share, then back): play the next item.
  next,

  /// "Tap anywhere to skip" (after 400 ms): skip every remaining
  /// celebration. The commerce offer still comes last, behind its gates.
  skipAll,
}

/// Shows the items of a [CelebrationSequence]. The scan flow, Journey and Map
/// each provide one, so the queue stays the only place that decides what
/// plays (ADR-197 decision 3).
abstract interface class CelebrationPresenter {
  /// Plays the routine beats (one call for all of them).
  Future<void> showBeats(List<CelebrationBeat> beats);

  /// Plays one full-screen moment. [still] is true in Calm mode: no
  /// confetti, no sound, a light haptic.
  Future<MomentOutcome> showMoment(CelebrationMoment moment, {bool still});

  /// The moments that did not fit under the cap, in one card.
  Future<MomentOutcome> showSummary(List<CelebrationMoment> moments);

  /// The commerce offer (ADR-094 / M222 tee). Applies its own ADR-180 gates.
  Future<void> showCommerce();
}

/// The app-wide celebration queue (M332, ADR-197).
///
/// - [add] collects events (a scan result, a level-up, a records diff).
/// - [plan] classifies each as beat or moment and merges them into one
///   [CelebrationSequence]: beats, then at most `maxMoments` moments by
///   importance, then a summary of the rest, then commerce.
/// - [play] runs a sequence through a [CelebrationPresenter], honours
///   skip-all and logs `celebration_shown` / `celebration_skipped`.
///
/// Everything is computed from local data, so it plays before any sync.
class CelebrationQueue {
  CelebrationQueue({
    required CelebrationTierRules Function() rules,
    required CelebrationMode Function() mode,
    JourneyAnalytics? analytics,
  }) : _rules = rules,
       _mode = mode,
       _analytics = analytics;

  final CelebrationTierRules Function() _rules;
  final CelebrationMode Function() _mode;
  final JourneyAnalytics? _analytics;

  final List<CelebrationEvent> _pending = [];

  /// Events waiting to be planned.
  List<CelebrationEvent> get pending => List.unmodifiable(_pending);

  void add(Iterable<CelebrationEvent> events) => _pending.addAll(events);

  /// Plans everything pending and clears it.
  CelebrationSequence drain({bool offerCommerce = false}) {
    final seq = plan(_pending, offerCommerce: offerCommerce);
    _pending.clear();
    return seq;
  }

  /// Plans [events] with the current rules and mode (no side effects).
  CelebrationSequence plan(
    List<CelebrationEvent> events, {
    bool offerCommerce = false,
  }) => planCelebrations(
    events,
    rules: _rules(),
    mode: _mode(),
    offerCommerce: offerCommerce,
  );

  /// Plays [sequence]. Returns true when the user skipped.
  Future<bool> play(
    CelebrationSequence sequence,
    CelebrationPresenter presenter,
  ) async {
    final still = _mode() == CelebrationMode.calm;
    var skipped = false;

    if (sequence.beats.isNotEmpty) {
      for (final _ in sequence.beats) {
        _analytics?.celebrationShown(CelebrationTier.beat.name);
      }
      await presenter.showBeats(sequence.beats);
    }

    for (final m in sequence.moments) {
      _analytics?.celebrationShown(CelebrationTier.moment.name);
      final outcome = await presenter.showMoment(m, still: still);
      if (outcome == MomentOutcome.skipAll) {
        _analytics?.celebrationSkipped(CelebrationTier.moment.name);
        skipped = true;
        break;
      }
    }

    if (!skipped && sequence.summary.isNotEmpty) {
      _analytics?.celebrationShown('summary');
      final outcome = await presenter.showSummary(sequence.summary);
      if (outcome == MomentOutcome.skipAll) {
        _analytics?.celebrationSkipped('summary');
        skipped = true;
      }
    }

    // Commerce is always last, skipped or not; its own gates decide.
    if (sequence.offerCommerce) await presenter.showCommerce();
    return skipped;
  }
}

/// Classifies and merges one batch of events (pure; see [CelebrationQueue]).
CelebrationSequence planCelebrations(
  List<CelebrationEvent> events, {
  required CelebrationTierRules rules,
  CelebrationMode mode = CelebrationMode.full,
  bool offerCommerce = false,
}) {
  if (mode == CelebrationMode.off) {
    return CelebrationSequence(offerCommerce: offerCommerce);
  }

  final beats = <CelebrationBeat>[];
  final moments = <CelebrationMoment>[];

  for (final e in events) {
    switch (e.type) {
      case CelebrationEventType.newTrips:
      case CelebrationEventType.achievementUnlocked:
        if (e.ids.isNotEmpty) beats.add(CelebrationBeat(e));
      case CelebrationEventType.newCountries:
        if (e.codes.isEmpty) break;
        beats.add(CelebrationBeat(e));
        final t = rules.crossedThreshold(e.countBefore, e.countAfter);
        if (t != null) {
          moments.add(
            CelebrationMoment(
              kind: CelebrationMomentKind.countryCount,
              number: '$t',
              headline: 'COUNTRIES',
              praise: _countPraise(t),
              rank: t,
              codes: e.codes,
            ),
          );
        }
        if (rules.continentIsMoment) {
          for (final c in e.newContinents) {
            moments.add(
              CelebrationMoment(
                kind: CelebrationMomentKind.newContinent,
                headline: 'NEW CONTINENT · ${c.toUpperCase()}',
                praise: 'A whole new part of the world. Welcome to $c.',
                codes: e.codes,
              ),
            );
          }
        }
      case CelebrationEventType.levelUp:
        final label = e.levelLabel ?? 'Traveller';
        if (rules.levelUpIsMoment) {
          moments.add(
            CelebrationMoment(
              kind: CelebrationMomentKind.levelUp,
              number: e.level == null ? null : 'LEVEL ${e.level}',
              headline: label.toUpperCase(),
              praise: "You're now a $label. The world keeps opening up.",
              rank: e.level ?? 0,
            ),
          );
        } else {
          beats.add(CelebrationBeat(e));
        }
      case CelebrationEventType.recordSet:
        if (rules.recordIsMoment) {
          moments.add(
            CelebrationMoment(
              kind: CelebrationMomentKind.record,
              number: 'NEW RECORD',
              headline: (e.title ?? 'Personal best').toUpperCase(),
              praise: e.detail ?? 'A new personal best.',
              badgeId: e.ids.firstOrNull,
            ),
          );
        } else {
          beats.add(CelebrationBeat(e));
        }
      case CelebrationEventType.surpriseBadge:
        if (rules.surpriseIsMoment) {
          moments.add(
            CelebrationMoment(
              kind: CelebrationMomentKind.surpriseBadge,
              number: 'SURPRISE',
              headline: (e.title ?? 'Badge').toUpperCase(),
              praise: e.detail ?? 'You found a hidden badge.',
              badgeId: e.ids.firstOrNull,
            ),
          );
        } else {
          beats.add(CelebrationBeat(e));
        }
      case CelebrationEventType.heritageResult:
        // M373: 3 stars is a moment, 1–2 a beat, a miss plays nothing.
        if (e.stars >= 3) {
          moments.add(
            CelebrationMoment(
              kind: CelebrationMomentKind.heritageExpert,
              number: '★★★',
              headline: 'EXPERT EYE',
              praise: 'Solved on clue ${e.countAfter}.',
              rank: e.stars,
            ),
          );
        } else if (e.stars >= 1) {
          beats.add(CelebrationBeat(e));
        }
    }
  }

  // M343 milestone-only variant: country-count milestones are the only
  // celebrations. Nothing earned changes; only what plays.
  // A Heritage Daily result is a game score, not a travel celebration, so it
  // keeps its tier (M373).
  if (rules.milestoneOnly) {
    beats.removeWhere(
      (b) => b.event.type != CelebrationEventType.heritageResult,
    );
    moments.removeWhere(
      (m) =>
          m.kind != CelebrationMomentKind.countryCount &&
          m.kind != CelebrationMomentKind.heritageExpert,
    );
  }

  // Stable sort: importance, then rank; equal items keep event order.
  final indexed =
      moments.indexed.toList()..sort((a, b) {
        final c = b.$2.kind.importance.compareTo(a.$2.kind.importance);
        if (c != 0) return c;
        final r = b.$2.rank.compareTo(a.$2.rank);
        return r != 0 ? r : a.$1.compareTo(b.$1);
      });
  final ordered = [for (final i in indexed) i.$2];

  final cap =
      mode == CelebrationMode.calm
          ? (rules.maxMoments < 1 ? rules.maxMoments : 1)
          : rules.maxMoments;
  final shown = ordered.take(cap).toList();
  final rest = ordered.skip(shown.length).toList();

  return CelebrationSequence(
    beats: beats,
    moments: shown,
    summary: rest,
    offerCommerce: offerCommerce,
  );
}

String _countPraise(int n) => switch (n) {
  5 => 'Five countries. The map is filling in.',
  10 => "Ten countries — you're a real traveller.",
  25 => 'Twenty-five countries. Seriously well travelled.',
  50 => 'Fifty countries. A quarter of the world.',
  100 => 'One hundred countries. Legendary.',
  150 => 'One hundred and fifty countries. Almost nowhere left to go.',
  _ => '$n countries. What a journey.',
};

/// The app-wide queue. Rules and mode are read at plan / play time so a
/// Remote Config update or a Settings change applies to the next scan.
final celebrationQueueProvider = Provider<CelebrationQueue>(
  (ref) => CelebrationQueue(
    rules: () => ref.read(celebrationTierRulesProvider),
    mode: () => ref.read(celebrationModeProvider),
    analytics: ref.read(journeyAnalyticsProvider),
  ),
);
