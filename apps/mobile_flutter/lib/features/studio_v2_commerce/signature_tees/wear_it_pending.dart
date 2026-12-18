import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/analytics/app_analytics.dart';
import '../../world_leap/application/world_leap_analytics_service.dart'
    show IAnalyticsLogger;
import 'wear_it.dart';

/// M367 "Merch after memories" (`ux_v3_structure`, ADR-199).
///
/// With the flag on, a scan never shows the "Wear it" sheet at the moment of
/// discovery. The scan records a pending offer here instead, and the next
/// app open (a cold start, or a resume after [kWearItNextOpenAway] away)
/// shows it once, behind the usual guard rails (commerce on, Tee
/// suggestions on, not the first import, not muted).

/// How long the app must have been away for a resume to count as the "next
/// open".
const Duration kWearItNextOpenAway = Duration(minutes: 30);

/// A "Wear it" offer waiting for the next app open.
class PendingWearIt {
  const PendingWearIt({
    required this.codes,
    required this.isFirstImport,
    required this.recordedAt,
  });

  /// The new countries, upper-case, in scan order.
  final List<String> codes;
  final bool isFirstImport;
  final DateTime recordedAt;

  Map<String, Object> toJson() => {
    'codes': codes,
    'firstImport': isFirstImport,
    'at': recordedAt.millisecondsSinceEpoch,
  };

  static PendingWearIt? fromJson(Object? json) {
    if (json is! Map) return null;
    final codes = json['codes'];
    final at = json['at'];
    if (codes is! List || at is! int) return null;
    return PendingWearIt(
      codes: [
        for (final c in codes)
          if (c is String) c,
      ],
      isFirstImport: json['firstImport'] == true,
      recordedAt: DateTime.fromMillisecondsSinceEpoch(at),
    );
  }
}

/// Whether [pending] may show now, as a pure function.
///
/// A cold start always counts as the next open (the offer was recorded in an
/// earlier session). A resume counts when the app was away at least
/// [kWearItNextOpenAway] and the offer was recorded before it went away, so
/// a scan that finished in the background never pitches on its return.
bool isWearItNextOpen({
  required PendingWearIt pending,
  required bool coldStart,
  required DateTime? backgroundedAt,
  required DateTime now,
}) {
  if (coldStart) return true;
  if (backgroundedAt == null) return false;
  if (now.difference(backgroundedAt) < kWearItNextOpenAway) return false;
  return !pending.recordedAt.isAfter(backgroundedAt);
}

const String _kPendingKey = 'wear_it.pending_v1';

/// The pending offer, in SharedPreferences.
class WearItPendingStore {
  const WearItPendingStore();

  Future<PendingWearIt?> read() async {
    final raw = (await SharedPreferences.getInstance()).getString(_kPendingKey);
    if (raw == null) return null;
    try {
      return PendingWearIt.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  /// Records [codes] for the next open. A second scan before then adds its
  /// countries to the same offer (still one sheet).
  Future<void> record(
    List<String> codes, {
    required bool isFirstImport,
    required DateTime now,
  }) async {
    final upper = [for (final c in codes) c.toUpperCase()];
    if (upper.isEmpty) return;
    final previous = await read();
    final merged = <String>[
      ...?previous?.codes,
      for (final c in upper)
        if (!(previous?.codes.contains(c) ?? false)) c,
    ];
    final next = PendingWearIt(
      codes: merged,
      // Only the very first import is skipped; a later scan is not.
      isFirstImport: (previous?.isFirstImport ?? true) && isFirstImport,
      recordedAt: now,
    );
    await (await SharedPreferences.getInstance()).setString(
      _kPendingKey,
      jsonEncode(next.toJson()),
    );
  }

  Future<void> clear() async =>
      (await SharedPreferences.getInstance()).remove(_kPendingKey);
}

final wearItPendingStoreProvider = Provider<WearItPendingStore>(
  (ref) => const WearItPendingStore(),
);

// ── Conversion guard rail (analytics) ────────────────────────────────────────

const String kEventWearItShown = 'wear_it_shown';
const String kEventWearItTapped = 'wear_it_tapped';

/// Where a "Wear it" offer was shown.
abstract final class WearItSource {
  /// The M367 next-open sheet (`ux_v3_structure` on).
  static const nextOpen = 'next_open';

  /// The trip/memory sheet's tee row.
  static const tripSheet = 'trip_sheet';

  /// The legacy sheet straight after the celebration (flag off): the
  /// baseline the guard rail compares against.
  static const celebration = 'celebration';

  /// The scan result's "Make my travel shirt" and Settings preview.
  static const preview = 'preview';
}

/// `wear_it_shown` / `wear_it_tapped` with their [WearItSource], so tee
/// conversion can be watched as the offer moves (guard rail: it must not
/// fall). Anonymous: the source and the offer kind, never countries.
class WearItAnalytics {
  const WearItAnalytics(this._logger);

  final IAnalyticsLogger _logger;

  Future<void> shown(String source, {String? kind}) => _logger.logEvent(
    kEventWearItShown,
    {'source': source, if (kind != null) 'kind': kind},
  );

  Future<void> tapped(String source, {String? kind}) => _logger.logEvent(
    kEventWearItTapped,
    {'source': source, if (kind != null) 'kind': kind},
  );
}

final wearItAnalyticsProvider = Provider<WearItAnalytics>(
  (ref) => WearItAnalytics(ref.watch(appAnalyticsProvider)),
);

/// The offer kind for analytics.
String wearItKind(WearItOffer offer) => switch (offer) {
  WearItSingle() => 'single',
  WearItPair() => 'pair',
  WearItMany() => 'many',
};
