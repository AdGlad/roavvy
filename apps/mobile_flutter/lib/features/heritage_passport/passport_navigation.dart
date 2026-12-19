import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../core/country_names.dart';
import '../../core/providers.dart';
import '../map/country_profile_screen.dart';
import '../travel_timeline/trip_detail_sheet.dart';

// "You've been here!" links (M375): to the trip that brought the user near
// the site, else to the visited country's profile.

/// The link label: "Your Jordan trip, 2023" or "Your Jordan page".
String beenHereLinkLabel(BeenHereMatch m, {TripRecord? trip}) {
  final name = kCountryNames[m.countryCode] ?? m.countryCode;
  if (trip != null) return 'Your $name trip, ${trip.startedOn.year}';
  return 'Your $name page';
}

/// The trip [m] links to, when it is still in the trip list.
TripRecord? beenHereTrip(WidgetRef ref, BeenHereMatch m) {
  final id = m.tripId;
  if (id == null) return null;
  final trips = ref.read(tripListProvider).valueOrNull ?? const [];
  for (final t in trips) {
    if (t.id == id) return t;
  }
  return null;
}

/// Opens the trip sheet (existing trip navigation) or the country profile.
Future<void> openBeenHere(
  BuildContext context,
  WidgetRef ref,
  BeenHereMatch m,
) async {
  final trip = beenHereTrip(ref, m);
  if (trip != null) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TripDetailSheet(trip: trip, isFirstVisit: false),
    );
    return;
  }
  if (m.countryCode.isEmpty) return;
  final visits = ref.read(effectiveVisitsProvider).valueOrNull ?? const [];
  final visit = visits.where((v) => v.countryCode == m.countryCode).firstOrNull;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder:
          (_) => CountryProfileScreen(isoCode: m.countryCode, visit: visit),
    ),
  );
}
