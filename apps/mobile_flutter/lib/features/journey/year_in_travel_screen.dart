import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../share_card/share_card_data.dart';
import '../share_card/share_card_renderer.dart';
import '../share_card/share_card_style.dart';
import '../share_card/year_in_travel_style.dart';
import 'model/year_in_travel.dart';
import 'model/year_in_travel_copy.dart';
import 'journey_flags.dart' show recapGuessEnabledProvider, recapTimingProvider;
import 'recap/recap_analytics.dart';
import 'recap/recap_archive.dart' show RecapYearChips;
import 'recap/recap_assets.dart';
import 'recap/recap_beat.dart';
import 'recap/recap_choices_store.dart';
import 'recap/recap_photos.dart';
import 'recap/recap_player.dart';
import 'recap/recap_script.dart';
import 'recap/recap_season.dart' show RecapSeasonCopy, recapSoFar;
import 'recap/recap_share_reward.dart';
import 'recap/recap_theme.dart';
import 'recap/slides/recap_flip_flags.dart';
import 'recap/slides/recap_guess_slide.dart';
import 'recap/slides/recap_next_slide.dart';
import 'recap/slides/recap_photo_picker.dart';
import 'recap/slides/recap_share_slide.dart';
import 'recap/slides/recap_trip_of_year_slide.dart';
import 'year_in_travel_providers.dart';
import 'year_recap_flags.dart';
import 'year_recap_launcher.dart';

export '../share_card/year_in_travel_style.dart' show yearSlideKindOf;
export 'recap/recap_assets.dart'
    show recapFlagAssetsProvider, recapHeroPhotoProvider, recapWorldMapProvider;

/// Renders slides to PNG files and returns their paths. Swappable in tests.
typedef YearSlideExporter =
    Future<List<String>> Function(
      List<YearInTravelSlideStyle> slides,
      ShareCardData mapData,
    );

/// Shares finished slide files. Swappable in tests.
typedef YearSlideSender =
    Future<void> Function(List<String> paths, String text, Rect? origin);

Future<List<String>> _exportSlides(
  List<YearInTravelSlideStyle> slides,
  ShareCardData mapData,
) async {
  final paths = <String>[];
  for (final s in slides) {
    final png = await ShareCardRenderer.renderPng(
      s,
      mapData,
      ShareCardFormat.story,
    );
    final file = await ShareCardRenderer.writeTemp(
      png,
      s,
      ShareCardFormat.story,
    );
    paths.add(file.path);
  }
  return paths;
}

Future<void> _shareSlides(List<String> paths, String text, Rect? origin) =>
    Share.shareXFiles(
      [for (final p in paths) XFile(p, mimeType: 'image/png')],
      text: text,
      subject: 'My year in travel, mapped by Roavvy',
      sharePositionOrigin: origin,
    );

/// Opens the Year in Travel story for [year].
Future<void> openYearInTravel(BuildContext context, int year) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => YearInTravelScreen(year: year),
      ),
    );

/// The Year in Travel story (M339; player M347; slides and graphic system
/// M348): full-bleed slides on chapter grounds played by [RecapPlayer].
/// Every slide is a share card drawn by the same code: Share sends the
/// current one at 1080×1920, Share all sends the whole set.
class YearInTravelScreen extends ConsumerStatefulWidget {
  const YearInTravelScreen({
    super.key,
    required this.year,
    this.export = _exportSlides,
    this.send = _shareSlides,
  });

  final int year;
  final YearSlideExporter export;
  final YearSlideSender send;

  @override
  ConsumerState<YearInTravelScreen> createState() => _YearInTravelScreenState();
}

class _YearInTravelScreenState extends ConsumerState<YearInTravelScreen> {
  bool _sharing = false;
  int _index = 0;

  // M350 share to unlock: the unlock beat on show, and whether anything
  // was shared this session (the share slide's tee offer waits for it).
  RecapShareUnlock? _unlock;
  bool _shared = false;
  Timer? _unlockTimer;

  @override
  void dispose() {
    _unlockTimer?.cancel();
    super.dispose();
  }

  /// After a share: claim the year's badge and XP (once per year) and play
  /// the unlock beat the first time.
  Future<void> _claimShareReward() async {
    if (mounted) setState(() => _shared = true);
    final unlock = await ref.read(recapShareRewardProvider).claim(widget.year);
    if (unlock == null || !mounted) return;
    setState(() => _unlock = unlock);
    _unlockTimer?.cancel();
    _unlockTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _unlock = null);
    });
  }

  Future<void> _share(
    BuildContext buttonContext,
    List<YearInTravelSlideStyle> slides,
    ShareCardData mapData, {
    VoidCallback? onShared,
  }) async {
    if (_sharing) return;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin =
        box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    // M349: choose up to 4 photos first (only these may go on a card).
    final choices = ref.read(recapChoicesProvider(widget.year).notifier);
    final photoIds =
        ref.read(recapYearPhotoIdsProvider(widget.year)).valueOrNull ??
        const <String>[];
    if (photoIds.isNotEmpty) {
      final picked = await showRecapPhotoPicker(
        context,
        assetIds: photoIds,
        initial:
            ref
                .read(recapChoicesProvider(widget.year))
                .valueOrNull
                ?.pickedPhotoIds ??
            const [],
      );
      if (picked == null || !mounted) return;
      await choices.setPickedPhotos(picked);
    }
    final picked =
        ref.read(recapChoicesProvider(widget.year)).valueOrNull ??
        RecapChoices.empty;
    if (!mounted) return;
    setState(() => _sharing = true);
    try {
      // ADR-198 rule 4: every exported card goes through the guard.
      final paths = await widget.export([
        for (final s in slides)
          YearInTravelSlideStyle(
            s.data,
            s.kind,
            assets: s.assets.forShare(picked),
            soFar: s.soFar,
            trip: s.trip,
          ),
      ], mapData);
      await widget.send(
        paths,
        'My ${widget.year} in travel, mapped by Roavvy · roavvy.com',
        origin,
      );
      onShared?.call();
      unawaited(choices.markShared());
      unawaited(_claimShareReward());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not share. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(yearInTravelProvider(widget.year));
    final data = dataAsync.valueOrNull;
    var ground = RecapColors.navy;
    if (data != null) {
      final script = RecapScript.build(
        data,
        guessEnabled: ref.watch(recapGuessEnabledProvider),
      );
      if (script.isNotEmpty) {
        final at = script[_index.clamp(0, script.length - 1)].kind;
        final kind = yearSlideKindOf(at);
        if (kind != null) {
          ground = YearInTravelSlideStyle(data, kind).ground.bottom;
        } else if (at == RecapSlideKind.tripOfYear) {
          ground = RecapColors.photoGround;
        }
      }
    }
    return Scaffold(
      backgroundColor: ground,
      body: SafeArea(
        child: dataAsync.when(
          loading:
              () => const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
          error:
              (e, _) => Center(
                child: Text(
                  'Could not load your year.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8)),
                ),
              ),
          data: (data) => _story(context, data),
        ),
      ),
    );
  }

  Widget _story(BuildContext context, YearInTravelData data) {
    final choices =
        ref.watch(recapShareChoicesProvider(data.year)).valueOrNull ??
        RecapChoices.empty;
    final script = RecapScript.build(
      data,
      choices: choices,
      timing: ref.watch(recapTimingProvider),
      guessEnabled: ref.watch(recapGuessEnabledProvider),
    );
    // Warm the picker's photo ids (M349).
    ref.watch(recapYearPhotoIdsProvider(data.year));
    final flagAssets =
        ref.watch(recapFlagAssetsProvider(data.year)).valueOrNull ??
        RecapSlideAssets.none;
    // Share cards use these assets without the (unpicked) hero photo.
    // A photo the user picked is the only one a card may carry (M350).
    final shareAssets = flagAssets.copyWith(
      worldMap: ref.watch(recapWorldMapProvider),
      pickedPhoto: ref.watch(recapPickedPhotoProvider(data.year)).valueOrNull,
      flagColours: {
        ...flagAssets.flagColours,
        ...?ref.watch(recapTripOfYearColoursProvider(data.year)).valueOrNull,
      },
    );
    final screenAssets = shareAssets.copyWith(
      heroPhoto: ref.watch(recapHeroPhotoProvider(data.year)).valueOrNull,
    );
    final now = ref.watch(yearInTravelClockProvider)();
    final soFar = now.year == data.year;
    // Script index → its card; the share slide (M350) has none.
    final cardOf = <int, YearInTravelSlideStyle>{
      for (var i = 0; i < script.length; i++)
        if (yearSlideKindOf(script[i].kind) case final k?)
          i: YearInTravelSlideStyle(data, k, assets: shareAssets, soFar: soFar),
    };
    final slides = cardOf.values.toList();
    final mapData = YearInTravelSlideStyle.yearMapData(data);
    final analytics = ref.read(recapAnalyticsProvider);

    final player = RecapPlayer(
      slides: script,
      onSlideViewed: (i, viewed, skipped) {
        if (i >= script.length) return;
        analytics.slideView(
          index: i,
          kind: script[i].kind,
          viewed: viewed,
          skipped: skipped,
        );
      },
      onComplete: analytics.recapComplete,
      title: YearInTravelCopy.entryTitle(data.year),
      header: RecapYearChips(year: data.year),
      onIndexChanged: (i) => setState(() => _index = i),
      slideBuilder: (context, index, handle) {
        // M351: the Next slide is interactive, drawn as widgets.
        if (script[index].kind == RecapSlideKind.next) {
          return Semantics(
            label:
                'Slide ${index + 1} of ${script.length}: '
                '${cardOf[index]?.label ?? 'Next year'}.',
            child: RecapNextSlide(data: data, handle: handle),
          );
        }
        final shared = cardOf[index];
        // M349 interactive slides.
        switch (script[index].kind) {
          case RecapSlideKind.guess:
            return RecapGuessSlide(data: data, handle: handle);
          case RecapSlideKind.tripOfYear:
            return RecapTripOfYearSlide(data: data, handle: handle);
          default:
        }
        if (shared == null) {
          return Semantics(
            label: 'Slide ${index + 1} of ${script.length}: Share your year',
            child: RecapShareSlide(
              data: data,
              choices: choices,
              assets: shareAssets,
              soFar: soFar,
              story: slides,
              shared: _shared,
              onShare:
                  (b, option, cards) => _share(
                    b,
                    cards,
                    mapData,
                    onShared:
                        () => analytics.recapShare(
                          kind: option.analyticsKind,
                          persona: data.persona,
                        ),
                  ),
            ),
          );
        }
        final slide = YearInTravelSlideStyle(
          data,
          shared.kind,
          assets: screenAssets,
          soFar: soFar,
        );
        return Semantics(
          label:
              'Slide ${index + 1} of ${script.length}: ${slide.label}. '
              '${recapSlideFact(data, slide.kind, soFar: soFar)}',
          child: _beat(data, slide.kind, (t) {
            final view = RecapSlideView(style: slide, t: t);
            return slide.kind == YearSlideKind.firstVisits
                ? RecapFlipFlags(style: slide, handle: handle, child: view)
                : view;
          }),
        );
      },
      actionsBuilder:
          (context, index) =>
              cardOf[index] == null
                  ? const SizedBox.shrink()
                  : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Builder(
                        builder:
                            (b) => OutlinedButton.icon(
                              key: const Key('yit_share'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white54),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed:
                                  _sharing
                                      ? null
                                      : () => _share(
                                        b,
                                        [cardOf[index]!],
                                        mapData,
                                        onShared:
                                            () => analytics.recapShare(
                                              kind: script[index].kind.name,
                                              persona: data.persona,
                                            ),
                                      ),
                              icon: const Icon(Icons.ios_share, size: 18),
                              label: const Text('Share'),
                            ),
                      ),
                      const SizedBox(width: 4),
                      Builder(
                        builder:
                            (b) => TextButton(
                              key: const Key('yit_share_all'),
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed:
                                  _sharing
                                      ? null
                                      : () => _share(
                                        b,
                                        slides,
                                        mapData,
                                        onShared:
                                            () => analytics.recapShare(
                                              kind: kRecapShareAll,
                                              persona: data.persona,
                                            ),
                                      ),
                              child: const Text('Share all'),
                            ),
                      ),
                    ],
                  ),
    );
    final unlock = _unlock;
    // Always a Stack, so showing the unlock beat keeps the player's state.
    return Stack(
      children: [
        player,
        if (unlock != null)
          Positioned(
            top: 56,
            left: 16,
            right: 16,
            child: Center(
              child: RecapShareUnlockBeat(
                unlock: unlock,
                onDismiss: () => setState(() => _unlock = null),
              ),
            ),
          ),
      ],
    );
  }

  /// Wraps a slide in its beat per the plan's motion table (count-up,
  /// flag stamp, route draw, persona reveal); slides without a beat paint
  /// their final state.
  Widget _beat(
    YearInTravelData data,
    YearSlideKind kind,
    Widget Function(double t) child,
  ) {
    if (kind == YearSlideKind.firstVisits) {
      final n = data.countryCodes.length;
      final callout = data.newContinents.isNotEmpty;
      final ms = RecapStamp.totalMs(n, callout: callout);
      if (ms == 0) return child(1);
      return RecapBeat(
        kind: RecapBeatKind.stamp,
        duration: Duration(milliseconds: ms),
        marks: RecapStamp.marks(n, callout: callout),
        markEvent: RecapBeatEvent.flagStamp,
        event: callout ? RecapBeatEvent.newContinent : null,
        builder: (_, t) => child(t),
      );
    }
    final (RecapBeatKind, RecapBeatEvent?)? beat = switch (kind) {
      YearSlideKind.intro ||
      YearSlideKind.biggestTrip ||
      YearSlideKind.numbers ||
      YearSlideKind.progress ||
      YearSlideKind
          .records => (RecapBeatKind.countUp, RecapBeatEvent.countUpLands),
      YearSlideKind.route || YearSlideKind.map => (RecapBeatKind.draw, null),
      YearSlideKind.persona => (
        RecapBeatKind.reveal,
        RecapBeatEvent.personaReveal,
      ),
      _ => null,
    };
    if (beat == null) return child(1);
    return RecapBeat(
      kind: beat.$1,
      event: beat.$2,
      builder: (_, t) => child(t),
    );
  }
}

/// Each slide's fact as one sentence, for VoiceOver.
String recapSlideFact(
  YearInTravelData d,
  YearSlideKind kind, {
  bool soFar = false,
}) {
  String countries(int n) => YearInTravelCopy.plural(n, 'country', 'countries');
  final chips = recapCompareChips(d);
  final km = d.distanceKm;
  return switch (kind) {
    YearSlideKind.intro =>
      d.isHomeYear
          ? 'A home year. ${countries(d.allTimeCountryCount)} so far.'
          : '${countries(d.countryCount)} in ${d.year}${soFar ? ' so far' : ''}.',
    YearSlideKind.firstVisits =>
      d.firstVisitCodes.isEmpty
          ? '${countries(d.countryCount)}. Back to the places you love.'
          : '${countries(d.countryCount)}, '
              '${d.firstVisitCodes.length} for the first time: '
              '${d.firstVisitCodes.map(YearInTravelCopy.country).join(', ')}.'
              '${d.newContinents.isEmpty ? '' : ' First time in ${d.newContinents.join(' and ')}.'}',
    YearSlideKind.route =>
      '${YearInTravelCopy.plural(d.routeStops.length, 'stop')} in date order'
          '${km == null ? '' : ', at least ${recapThousands(km.round())} km'}.',
    YearSlideKind.biggestTrip => switch (d.biggestTrip) {
      null => 'No biggest trip this year.',
      final b =>
        '${b.countryCodes.length == 1 ? YearInTravelCopy.country(b.countryCodes.first) : (b.title ?? countries(b.countryCodes.length))}, '
            '${b.nights == 0 ? 'a day trip' : YearInTravelCopy.plural(b.nights, 'night')}.',
    },
    YearSlideKind.numbers =>
      '${YearInTravelCopy.plural(d.nightsAway, 'night')} away, '
          '${YearInTravelCopy.plural(d.photoCount, 'photo')}.'
          '${chips.isEmpty ? '' : ' Compared with ${d.previous!.year}: ${chips.join(', ')}.'}',
    YearSlideKind.progress =>
      '${d.worldPercentLabel} of the world: ${countries(d.allTimeCountryCount)}.',
    YearSlideKind.records =>
      '${YearInTravelCopy.plural(d.records.length, 'record')} set in ${d.year}.',
    YearSlideKind.map =>
      '${countries(d.isHomeYear ? d.allTimeCountryCount : d.countryCount)} so far.',
    YearSlideKind.persona =>
      'You travel like ${d.persona.title}, ${d.personaReason}.',
    YearSlideKind.nextYear => 'Make ${d.year + 1} yours.',
  };
}

/// One slide on screen, full-bleed at the device's size: the same painter
/// the share card uses (at beat progress [t]; 1 is the final state).
class RecapSlideView extends StatelessWidget {
  const RecapSlideView({super.key, required this.style, this.t = 1});

  final YearInTravelSlideStyle style;
  final double t;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: CustomPaint(
      key: const Key('yit_slide_paint'),
      painter: RecapSlidePainter(style, t: t),
    ),
  );
}

/// Paints one slide at the canvas size at beat progress [t].
class RecapSlidePainter extends CustomPainter {
  RecapSlidePainter(this.style, {this.t = 1});

  final YearInTravelSlideStyle style;
  final double t;

  @override
  void paint(Canvas canvas, Size size) => style.paintSlide(canvas, size, t: t);

  @override
  bool shouldRepaint(RecapSlidePainter old) => old.style != style || old.t != t;
}

/// The special node at the top of Journey (and on Stats) from 1 December to
/// 31 January: "Your 2026 in travel". Hidden outside that window and with
/// `journey_v2_phase3` off.
class YearInTravelEntryCard extends ConsumerWidget {
  const YearInTravelEntryCard({
    super.key,
    this.margin = const EdgeInsets.fromLTRB(12, 8, 12, 0),
    this.source = YearRecapSource.journeyNode,
  });

  final EdgeInsetsGeometry margin;

  /// Where this card sits, for the recap launcher (M345).
  final YearRecapSource source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final year = ref.watch(yearInTravelEntryYearProvider);
    if (year == null) return const SizedBox.shrink();
    final persona = ref.watch(yearInTravelProvider(year)).valueOrNull?.persona;
    // M351: "… so far" in December (year_recap_v2).
    final title =
        ref.watch(yearRecapV2Provider) &&
                recapSoFar(ref.watch(yearInTravelClockProvider)())
            ? RecapSeasonCopy.soFarTitle(year)
            : YearInTravelCopy.entryTitle(year);
    return Padding(
      padding: margin,
      child: Material(
        color: RecapColors.teal,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('year_in_travel_entry'),
          onTap: () => unawaited(openYearRecap(context, year, source)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: RecapColors.gold, width: 3),
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                  child: Text(
                    persona == null
                        ? '✨'
                        : YearInTravelSlideStyle.personaGlyph(persona),
                    style: const TextStyle(fontSize: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Your year as a story, ready to share',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.play_circle_fill, color: RecapColors.gold),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
