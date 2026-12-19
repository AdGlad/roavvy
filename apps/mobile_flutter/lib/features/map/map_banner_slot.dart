import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/banner_slot.dart';
import '../../core/providers.dart';
import '../../core/ux_v3_flags.dart';
import '../journey/year_in_travel_providers.dart';
import '../journey/year_recap_flags.dart';
import '../year_in_review/year_in_review_providers.dart';

/// The banners that compete for the Map's one slot (M364, R12).
enum MapBanner {
  /// "It's been a while — time for a new scan" (30 days since the last scan).
  scanNudge,

  /// Today's travel anniversary card.
  memory,

  /// The Daily Challenge / UNESCO Nearby chip row, while today's challenge
  /// is still to play.
  challenge,

  /// The December / January Year in Travel banner.
  recap,
}

/// Map slot: scan nudge > memory > challenge > recap. A dismissed scan nudge
/// rests a week, a dismissed recap banner three days.
const mapBannerSlot = BannerSlot<MapBanner>(
  priority: [
    MapBanner.scanNudge,
    MapBanner.memory,
    MapBanner.challenge,
    MapBanner.recap,
  ],
  cooldowns: {
    MapBanner.scanNudge: Duration(days: 7),
    MapBanner.recap: Duration(days: 3),
  },
);

/// When each Map banner was last dismissed (persisted).
final mapBannerDismissalsProvider = StateNotifierProvider<
  BannerDismissalsNotifier<MapBanner>,
  Map<MapBanner, DateTime>
>(
  (ref) => BannerDismissalsNotifier<MapBanner>(
    screen: 'map',
    values: MapBanner.values,
    clock: ref.read(bannerClockProvider),
  ),
);

/// The legacy per-year "recap banner dismissed" preference (M94), so the
/// slot agrees with the banner itself. Invalidate after dismissing.
final recapBannerDismissedProvider = FutureProvider.family<bool, int>((
  ref,
  year,
) async {
  try {
    final p = await SharedPreferences.getInstance();
    return p.getBool('yirDismissed:$year') ?? false;
  } catch (_) {
    return false;
  }
});

/// The year the Map recap banner is about: this year in December, last year
/// in January; null in any other month (no banner).
int? mapRecapYear(DateTime now) => switch (now.month) {
  12 => now.year,
  1 => now.year - 1,
  _ => null,
};

/// Banners that would show on the Map right now, before the slot picks one.
final mapBannerCandidatesProvider = Provider<Set<MapBanner>>((ref) {
  final out = <MapBanner>{};
  final now = ref.watch(bannerClockProvider)();

  // Scan nudge (ADR-085): visits, a scan 30+ days ago, not dismissed this
  // session.
  final hasVisits =
      (ref.watch(effectiveVisitsProvider).valueOrNull ?? const []).isNotEmpty;
  final lastScanAt = ref.watch(lastScanAtProvider).valueOrNull;
  if (hasVisits &&
      !ref.watch(scanNudgeDismissedProvider) &&
      lastScanAt != null &&
      now.difference(lastScanAt) >= const Duration(days: 30)) {
    out.add(MapBanner.scanNudge);
  }

  // Memory: today's anniversaries the user has not dismissed.
  final memories = ref.watch(todaysMemoriesProvider).valueOrNull ?? const [];
  final dismissed = ref.watch(memoriesDismissedProvider);
  if (memories.any((m) => !dismissed.contains(m.assetId))) {
    out.add(MapBanner.memory);
  }

  // Challenge: until today's challenge is played (solved or not). While it
  // loads, keep the chips (no flash).
  final progress = ref.watch(dailyChallengeProgressProvider);
  final played =
      progress.hasValue &&
      ((progress.value?.solved ?? false) || (progress.value?.failed ?? false));
  if (!played) out.add(MapBanner.challenge);

  // Recap: December / January, data for the year, not dismissed.
  final recapYear = mapRecapYear(ref.watch(yearInTravelClockProvider)());
  if (recapYear != null &&
      !(ref.watch(recapBannerDismissedProvider(recapYear)).valueOrNull ??
          true)) {
    final hasData =
        ref.watch(yearRecapV2Provider)
            ? (ref
                        .watch(yearInTravelProvider(recapYear))
                        .valueOrNull
                        ?.countryCodes ??
                    const [])
                .isNotEmpty
            : ref.watch(yearInReviewDataProvider(recapYear)).valueOrNull !=
                null;
    if (hasData) out.add(MapBanner.recap);
  }
  return out;
});

/// The one banner the Map shows, with `ux_v3_progress` on. Null either when
/// nothing is eligible or when the flag is off (each banner then follows its
/// own rules, as before); read [mapBannerSlotActiveProvider] to tell apart.
final mapActiveBannerProvider = Provider<MapBanner?>((ref) {
  if (!ref.watch(mapBannerSlotActiveProvider)) return null;
  return mapBannerSlot.pick(
    ref.watch(mapBannerCandidatesProvider),
    dismissedAt: ref.watch(mapBannerDismissalsProvider),
    now: ref.watch(bannerClockProvider)(),
  );
});

/// True when the Map uses the one-banner slot (`ux_v3_progress`).
final mapBannerSlotActiveProvider = Provider<bool>(
  (ref) => ref.watch(uxV3FlagsProvider).progress,
);
