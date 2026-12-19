// Year in Travel recap funnel events (M352, ADR-198 rule 9).
//
// Every event goes through the consent-gated [IAnalyticsLogger]
// (`AppAnalytics`), so nothing is sent until the user opts in. Parameters are
// enums and buckets only: no places, photos, country codes or exact counts.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart' show TravellerPersona;

import '../../../core/analytics/app_analytics.dart' show appAnalyticsProvider;
import '../../world_leap/application/world_leap_analytics_service.dart'
    show IAnalyticsLogger;
import '../year_recap_launcher.dart' show YearRecapSource;
import 'recap_script.dart' show RecapSlideKind;

const kEventRecapOpen = 'recap_open';
const kEventRecapSlideView = 'recap_slide_view';
const kEventRecapComplete = 'recap_complete';
const kEventRecapShare = 'recap_share';
const kEventRecapGuess = 'recap_guess';

/// `recap_share` kind when the whole set is shared ("Share all").
const kRecapShareAll = 'all';

/// How far a "guess how many countries" answer (M349) was from the truth.
enum RecapGuessDelta {
  exact,
  under,
  over;

  /// Compares [guess] with [actual]; only the direction leaves the device.
  static RecapGuessDelta of({required int guess, required int actual}) =>
      guess == actual
          ? exact
          : guess < actual
          ? under
          : over;
}

/// Buckets how long a slide was on screen, so no exact timings are sent.
String recapViewBucket(Duration viewed) {
  final ms = viewed.inMilliseconds;
  if (ms < 1000) return 'lt_1s';
  if (ms < 3000) return '1_3s';
  if (ms < 6000) return '3_6s';
  if (ms < 10000) return '6_10s';
  return '10s_plus';
}

/// Typed helpers for the recap funnel: open → slide views → complete →
/// share (plus guess, which M349 calls).
class RecapAnalytics {
  const RecapAnalytics(this._logger);

  final IAnalyticsLogger _logger;

  /// Slide indexes above this are sent as this value.
  static const kMaxIndex = 20;

  /// Year offsets above this are sent as this value.
  static const kMaxYearOffset = 10;

  static String _bool(bool b) => b ? 'true' : 'false';

  /// [yearOffset] is the current year minus the recap year; [soFar] is true
  /// for the year still in progress.
  Future<void> recapOpen({
    required YearRecapSource source,
    required int yearOffset,
    required bool soFar,
  }) => _logger.logEvent(kEventRecapOpen, {
    'source': source.analyticsName,
    'year_offset': yearOffset.clamp(0, kMaxYearOffset),
    'so_far': _bool(soFar),
  });

  /// One slide left the screen. [skipped] is true when the user moved on (or
  /// closed) before the slide finished, or skipped an interactive slide.
  Future<void> slideView({
    required int index,
    required RecapSlideKind kind,
    required Duration viewed,
    required bool skipped,
  }) => _logger.logEvent(kEventRecapSlideView, {
    'index': index.clamp(0, kMaxIndex),
    'kind': kind.name,
    'ms_viewed': recapViewBucket(viewed),
    'skipped': _bool(skipped),
  });

  /// The user reached the last slide.
  Future<void> recapComplete() =>
      _logger.logEvent(kEventRecapComplete, const {});

  /// A share went out. [kind] is the shared slide's [RecapSlideKind] name or
  /// [kRecapShareAll].
  Future<void> recapShare({
    required String kind,
    required TravellerPersona persona,
  }) =>
      _logger.logEvent(kEventRecapShare, {'kind': kind, 'persona': persona.id});

  /// The user answered the guess slide (M349).
  Future<void> recapGuess(RecapGuessDelta delta) =>
      _logger.logEvent(kEventRecapGuess, {'delta': delta.name});
}

/// The recap funnel logger. Consent-gated through [appAnalyticsProvider].
final recapAnalyticsProvider = Provider<RecapAnalytics>(
  (ref) => RecapAnalytics(ref.watch(appAnalyticsProvider)),
);
