import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'recap/recap_analytics.dart';
import 'year_in_travel_providers.dart' show yearInTravelClockProvider;
import 'year_in_travel_screen.dart';

/// Where a Year in Travel recap was opened from (M345, ADR-198). The
/// [analyticsName] is stable for the M352 funnel events.
enum YearRecapSource {
  mapBanner('map_banner'),
  statsCard('stats_card'),
  journeyNode('journey_node'),
  notification('notification'),
  archive('archive');

  const YearRecapSource(this.analyticsName);

  final String analyticsName;
}

/// Route name of the recap, so observers and tests can tell it apart.
const kYearRecapRouteName = 'year_recap';

/// The arguments the recap route carries in its [RouteSettings].
@immutable
class YearRecapRouteArgs {
  const YearRecapRouteArgs({required this.year, required this.source});

  final int year;
  final YearRecapSource source;

  @override
  bool operator ==(Object other) =>
      other is YearRecapRouteArgs &&
      other.year == year &&
      other.source == source;

  @override
  int get hashCode => Object.hash(year, source);
}

/// The one launcher for the annual recap (ADR-198): every entry point opens
/// the same Year in Travel screen for [year]. It does not check
/// `journey_v2_phase3`; callers gate on `year_recap_v2` (or, for the Journey
/// node, on phase 3).
///
/// Logs `recap_open` (M352; consent-gated) with the source, how many years
/// back the recap is, and whether the year is still in progress.
///
/// [replace] swaps the current route for the recap (the archive's year
/// chips in the recap header, M351) instead of pushing on top of it.
Future<void> openYearRecap(
  BuildContext context,
  int year,
  YearRecapSource source, {
  bool replace = false,
}) {
  _logRecapOpen(context, year, source);
  final nav = Navigator.of(context);
  final route = MaterialPageRoute<void>(
    fullscreenDialog: true,
    settings: RouteSettings(
      name: kYearRecapRouteName,
      arguments: YearRecapRouteArgs(year: year, source: source),
    ),
    builder: (_) => YearInTravelScreen(year: year),
  );
  return replace ? nav.pushReplacement(route) : nav.push(route);
}

void _logRecapOpen(BuildContext context, int year, YearRecapSource source) {
  try {
    final container = ProviderScope.containerOf(context, listen: false);
    final offset = container.read(yearInTravelClockProvider)().year - year;
    unawaited(
      container
          .read(recapAnalyticsProvider)
          .recapOpen(source: source, yearOffset: offset, soFar: offset <= 0),
    );
  } catch (_) {
    // No ProviderScope (bare widget tests): nothing to log to.
  }
}

/// Opens the recap when a Year in Travel notification cold-started the app;
/// [launchYear] reads the launch payload (normally
/// `NotificationService.getLaunchYearInReviewYear`). Returns whether it
/// opened. Called from the app shell, so it works on whichever tab the user
/// lands.
Future<bool> openYearRecapFromLaunch(
  BuildContext context, {
  required Future<int?> Function() launchYear,
}) async {
  final year = await launchYear();
  if (year == null || !context.mounted) return false;
  unawaited(openYearRecap(context, year, YearRecapSource.notification));
  return true;
}
