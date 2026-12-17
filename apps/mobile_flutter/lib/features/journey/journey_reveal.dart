import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../celebration/celebration_event.dart';
import 'model/journey_model.dart';

/// A pending post-scan reveal on Journey (M332, ADR-197).
///
/// The scan result's "See it on your Journey" adds the scan's events to the
/// app-wide `CelebrationQueue` and posts one of these; the shell switches to
/// Journey, which drops the new nodes in one by one and then plays the
/// queued moments over the path.
class JourneyRevealRequest {
  const JourneyRevealRequest({
    this.tripIds = const [],
    this.achievementIds = const [],
    this.newCodes = const [],
    this.offerCommerce = false,
    this.isFirstImport = false,
  });

  /// Trips this scan added (their nodes drop in).
  final List<String> tripIds;

  /// Achievements this scan unlocked (their nodes drop in after the trips).
  final List<String> achievementIds;

  /// New country codes, for Share on a moment and the tee offer.
  final List<String> newCodes;

  /// Whether the commerce offer comes last (behind its own gates).
  final bool offerCommerce;

  final bool isFirstImport;

  /// Every node id the reveal drops in.
  Set<String> get ids => {...tripIds, ...achievementIds};
}

/// The pending reveal, or null. Set by the scan result, consumed (reset to
/// null) by Journey; the shell listens to switch tabs.
final journeyRevealProvider = StateProvider<JourneyRevealRequest?>((_) => null);

/// The node ids carried by a path item (trip, unit, milestone, cluster).
Iterable<String> journeyItemIds(JourneyItem item) => switch (item) {
  JourneyTrip(:final trip) => [trip.id],
  JourneyTripUnit(:final trips) => [for (final t in trips) t.trip.id],
  JourneyMilestone(:final achievement) => [achievement.id],
  JourneyCluster(:final milestones) => [
    for (final m in milestones) m.achievement.id,
  ],
  _ => const <String>[],
};

/// Groups of node ids to drop in, one stamp beat per group, oldest first.
///
/// * one group per new-country beat (that country's new trips), in beat
///   order, so each new country gets its own beat;
/// * then each remaining new trip (a repeat visit) on its own, oldest first;
/// * then the new achievement nodes together.
///
/// Ids that are not on the path ([pathIds]) are left out; empty groups are
/// dropped.
List<Set<String>> revealDropGroups({
  required JourneyRevealRequest request,
  required List<CelebrationBeat> beats,
  required List<JourneyItem> items,
}) {
  final onPath = <String>{for (final it in items) ...journeyItemIds(it)};
  // Path order is newest first; walk it backwards for oldest first.
  final tripOrder = <String>[];
  final tripCountry = <String, String>{};
  for (final it in items.reversed) {
    final trips = switch (it) {
      JourneyTrip() => [it],
      JourneyTripUnit(:final trips) => trips,
      _ => const <JourneyTrip>[],
    };
    for (final t in trips) {
      tripOrder.add(t.trip.id);
      tripCountry[t.trip.id] = t.trip.countryCode.toUpperCase();
    }
  }
  final newTrips = [
    for (final id in tripOrder)
      if (request.tripIds.contains(id)) id,
  ];

  final groups = <Set<String>>[];
  final used = <String>{};
  for (final b in beats) {
    if (b.event.type != CelebrationEventType.newCountries) continue;
    final codes = {for (final c in b.event.codes) c.toUpperCase()};
    final g = {
      for (final id in newTrips)
        if (codes.contains(tripCountry[id]) && !used.contains(id)) id,
    };
    used.addAll(g);
    if (g.isNotEmpty) groups.add(g);
  }
  for (final id in newTrips) {
    if (used.add(id)) groups.add({id});
  }
  final ach = {
    for (final id in request.achievementIds)
      if (onPath.contains(id)) id,
  };
  if (ach.isNotEmpty) groups.add(ach);
  return groups;
}
