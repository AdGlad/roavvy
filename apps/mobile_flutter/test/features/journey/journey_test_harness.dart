import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_flutter/core/analytics/app_analytics.dart';
import 'package:mobile_flutter/core/providers.dart';
import 'package:mobile_flutter/features/journey/journey_flags.dart';
import 'package:mobile_flutter/features/journey/journey_providers.dart';
import 'package:mobile_flutter/features/journey/model/journey_model.dart';
import 'package:mobile_flutter/features/travel_timeline/travel_timeline_screen.dart';
import 'package:mobile_flutter/features/world_leap/application/world_leap_analytics_service.dart';
import 'package:shared_models/shared_models.dart';

/// Shared fixtures for the Journey phase 1 widget tests.

TripRecord journeyTrip(String id, String cc, DateTime start) => TripRecord(
  id: id,
  countryCode: cc,
  startedOn: start,
  endedOn: start.add(const Duration(days: 5)),
  photoCount: 3,
  isManual: false,
);

class RecordingLogger implements IAnalyticsLogger {
  final events = <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, parameters));
  }
}

/// Pumps [TravelTimelineScreen] with in-memory data.
///
/// [seenIds] null means "everything seen" (no new finds).
Widget journeyApp({
  required List<TripRecord> trips,
  bool phase1 = true,
  bool phase2 = false,
  Set<String> unlocked = const {},
  List<JourneyUnlock> rows = const [],
  Set<String>? seenIds,
  RecordingLogger? logger,
  VoidCallback? onScan,
  VoidCallback? onStats,
  bool realSeenStore = false,
  ValueListenable<bool>? tabActive,
  List<Override> extra = const [],
}) {
  final codes = {for (final t in trips) t.countryCode.toUpperCase()};
  return ProviderScope(
    overrides: [
      journeyFlagsProvider.overrideWithValue(
        JourneyFlags(phase1: phase1, phase2: phase2),
      ),
      tripListProvider.overrideWith((ref) async => trips),
      unlockedAchievementIdsProvider.overrideWith((ref) async => unlocked),
      journeyUnlockRowsProvider.overrideWith((ref) async => rows),
      // With [realSeenStore] the real JourneySeenStore runs on mocked
      // SharedPreferences, so markViewed round-trips.
      if (!realSeenStore)
        journeySeenIdsProvider.overrideWith(
          (ref) async => seenIds ?? {...trips.map((t) => t.id), ...unlocked},
        ),
      effectiveVisitsProvider.overrideWith(
        (ref) async => [
          for (final c in codes)
            EffectiveVisitedCountry(
              countryCode: c,
              hasPhotoEvidence: true,
              firstSeen: DateTime(2019),
            ),
        ],
      ),
      visitedHeritageProvider.overrideWith((ref) async => const []),
      if (logger != null)
        journeyAnalyticsProvider.overrideWithValue(JourneyAnalytics(logger)),
      ...extra,
    ],
    child: MaterialApp(
      // [tabActive] mimics MainShell's TickerMode per tab.
      home: ValueListenableBuilder<bool>(
        valueListenable: tabActive ?? ValueNotifier(true),
        builder:
            (_, active, child) => TickerMode(enabled: active, child: child!),
        child: TravelTimelineScreen(
          onNavigateToScan: onScan,
          onNavigateToStats: onStats,
        ),
      ),
    ),
  );
}
