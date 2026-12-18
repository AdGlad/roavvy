// Photos for the recap interactions (M349): trip-of-the-year thumbnails, a
// flipped flag's first photo and the share photo picker. Ids come from the
// trip memory sheet's existing path (M333, `tripPhotoIdsProvider`); pixels
// load per tile through the PhotoKit thumbnail bridge and never leave the
// device except on a card the user shares, and only photos they picked.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/providers.dart' show tripListProvider;
import '../../share_card/year_in_travel_style.dart' show RecapSlideAssets;
import '../../travel_timeline/trip_photos.dart'
    show sampleTripPhotos, tripPhotoIdsProvider, kTripPhotoLimit;
import '../year_in_travel_providers.dart';
import 'recap_script.dart' show RecapChoices;

/// The year's trips as [TripRecord]s (the ones its trip units are made of),
/// oldest first.
final recapYearTripsProvider = FutureProvider.autoDispose
    .family<List<TripRecord>, int>((ref, year) async {
      final data = await ref.watch(yearInTravelProvider(year).future);
      final all = await ref.watch(tripListProvider.future);
      final ids = {for (final u in data.trips) ...u.tripIds};
      return [
        for (final t in all)
          if (ids.contains(t.id)) t,
      ]..sort((a, b) => a.startedOn.compareTo(b.startedOn));
    });

/// The first photo id of the trip [tripId], or null (no photos, no access).
final recapTripFirstPhotoProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, tripId) async {
      final all = await ref.watch(tripListProvider.future);
      TripRecord? trip;
      for (final t in all) {
        if (t.id == tripId) trip = t;
      }
      if (trip == null) return null;
      final ids = await ref.watch(tripPhotoIdsProvider(trip).future);
      return ids.isEmpty ? null : ids.first;
    });

/// The first photo of [code]'s first trip in [year] (flip a flag).
final recapCountryFirstPhotoProvider = FutureProvider.autoDispose
    .family<String?, ({int year, String code})>((ref, key) async {
      final trips = await ref.watch(recapYearTripsProvider(key.year).future);
      for (final t in trips) {
        if (t.countryCode.toUpperCase() != key.code) continue;
        final id = await ref.watch(recapTripFirstPhotoProvider(t.id).future);
        if (id != null) return id;
      }
      return null;
    });

/// Photo ids the share picker offers for [year]: each trip's photos (as the
/// trip memory sheet samples them), spread across the year.
final recapYearPhotoIdsProvider = FutureProvider.autoDispose
    .family<List<String>, int>((ref, year) async {
      final trips = await ref.watch(recapYearTripsProvider(year).future);
      final ids = <String>[];
      for (final t in trips) {
        ids.addAll(await ref.watch(tripPhotoIdsProvider(t).future));
      }
      return sampleTripPhotos(ids, limit: kTripPhotoLimit);
    });

/// ADR-198 rule 4: only photos the user picked may be drawn on a share
/// image. Every share path builds its assets through [forShare].
extension RecapShareGuard on RecapSlideAssets {
  /// These assets for a share card: no hero photo (it was never picked),
  /// only the [RecapChoices.pickedPhotoIds] photos, and the picked cover
  /// photo (M350) only while something is picked.
  RecapSlideAssets forShare(RecapChoices choices) {
    final picked = choices.pickedPhotoIds.toSet();
    return RecapSlideAssets(
      flags: flags,
      flagColours: flagColours,
      worldMap: worldMap,
      pickedPhoto: picked.isEmpty ? null : pickedPhoto,
      photos: {
        for (final e in photos.entries)
          if (picked.contains(e.key)) e.key: e.value,
      },
    );
  }
}
