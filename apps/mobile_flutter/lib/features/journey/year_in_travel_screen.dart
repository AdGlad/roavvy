import 'dart:async';

import 'package:country_lookup/country_lookup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers.dart';
import '../share_card/lit_globe_style.dart';
import '../share_card/share_card_data.dart';
import '../share_card/share_card_renderer.dart';
import '../share_card/share_card_style.dart';
import '../share_card/year_in_travel_style.dart';
import 'model/year_in_travel.dart';
import 'model/year_in_travel_copy.dart';
import 'journey_flags.dart' show recapTimingProvider;
import 'recap/recap_analytics.dart';
import 'recap/recap_beat.dart';
import 'recap/recap_player.dart';
import 'recap/recap_script.dart';
import 'year_in_travel_providers.dart';
import 'year_recap_launcher.dart';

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

/// The Lit Globe for the map slide, or null without country polygons (tests,
/// dev entrypoints): the slide then shows the count instead.
final yearInTravelGlobeProvider = Provider<LitGlobeStyle?>((ref) {
  List<CountryPolygon> polygons;
  try {
    polygons = ref.watch(polygonsProvider);
  } catch (_) {
    return null;
  }
  return polygons.isEmpty ? null : LitGlobeStyle(polygons);
});

/// Opens the Year in Travel story for [year].
Future<void> openYearInTravel(BuildContext context, int year) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => YearInTravelScreen(year: year),
      ),
    );

/// The Year in Travel story (M339, building on M310 Travel Wrapped): 4–6
/// full-screen slides played by [RecapPlayer] (M347: auto-advance, hold to
/// pause, tap zones, beats). Every slide is a share card: Share sends the
/// current one at 1080×1920, Share all sends the whole set as several
/// images.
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
    setState(() => _sharing = true);
    try {
      final paths = await widget.export(slides, mapData);
      await widget.send(
        paths,
        'My ${widget.year} in travel, mapped by Roavvy · roavvy.com',
        origin,
      );
      onShared?.call();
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
    final globe = ref.watch(yearInTravelGlobeProvider);
    return Scaffold(
      backgroundColor: YearSlideColors.tealDeep,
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
          data: (data) => _story(context, data, globe),
        ),
      ),
    );
  }

  Widget _story(
    BuildContext context,
    YearInTravelData data,
    LitGlobeStyle? globe,
  ) {
    final script = RecapScript.build(
      data,
      timing: ref.watch(recapTimingProvider),
    );
    final slides = [
      for (final s in script)
        YearInTravelSlideStyle(data, yearSlideKindOf(s.kind)!, globe: globe),
    ];
    final mapData = YearInTravelSlideStyle.yearMapData(data);
    final analytics = ref.read(recapAnalyticsProvider);

    return RecapPlayer(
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
      slideBuilder: (context, index, _) {
        final slide = slides[index];
        return Semantics(
          label:
              'Slide ${index + 1} of ${slides.length}: ${slide.label}. '
              '${recapSlideFact(data, slide.kind)}',
          child: _beat(
            data,
            slide.kind,
            (t) => _SlidePreview(style: slide, mapData: mapData, t: t),
          ),
        );
      },
      actionsBuilder:
          (context, index) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Builder(
                builder:
                    (b) => OutlinedButton.icon(
                      key: const Key('yit_share'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      ),
                      onPressed:
                          _sharing
                              ? null
                              : () => _share(
                                b,
                                [slides[index]],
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
              const SizedBox(width: 8),
              Builder(
                builder:
                    (b) => TextButton(
                      key: const Key('yit_share_all'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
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
  }

  /// Wraps a slide in its beat (count-up, draw, reveal) per the plan's
  /// motion table; slides without a beat paint their final state.
  Widget _beat(
    YearInTravelData data,
    YearSlideKind kind,
    Widget Function(double t) child,
  ) {
    final (RecapBeatKind, RecapBeatEvent?)? beat = switch (kind) {
      YearSlideKind.intro => (
        RecapBeatKind.countUp,
        data.newContinents.isNotEmpty
            ? RecapBeatEvent.newContinent
            : RecapBeatEvent.countUpLands,
      ),
      YearSlideKind.firstVisits =>
        data.firstVisitCodes.isEmpty
            ? null
            : (RecapBeatKind.countUp, RecapBeatEvent.countUpLands),
      YearSlideKind.map => (RecapBeatKind.draw, null),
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

/// The M339 slide renderer for a recap slide kind, or null when the kind
/// has no renderer yet.
YearSlideKind? yearSlideKindOf(RecapSlideKind kind) => switch (kind) {
  RecapSlideKind.intro => YearSlideKind.intro,
  RecapSlideKind.firstVisits => YearSlideKind.firstVisits,
  RecapSlideKind.biggestTrip => YearSlideKind.biggestTrip,
  RecapSlideKind.records => YearSlideKind.records,
  RecapSlideKind.map => YearSlideKind.map,
  RecapSlideKind.persona => YearSlideKind.persona,
  RecapSlideKind.nextYear => YearSlideKind.nextYear,
  _ => null,
};

/// Each slide's fact as one sentence, for VoiceOver.
String recapSlideFact(YearInTravelData d, YearSlideKind kind) {
  String countries(int n) => YearInTravelCopy.plural(n, 'country', 'countries');
  return switch (kind) {
    YearSlideKind.intro =>
      d.isHomeYear
          ? 'A home year. ${countries(d.allTimeCountryCount)} so far.'
          : '${countries(d.countryCount)} in ${d.year}.',
    YearSlideKind.firstVisits =>
      d.firstVisitCodes.isEmpty
          ? 'Back to the places you love.'
          : '${YearInTravelCopy.plural(d.firstVisitCodes.length, 'new country', 'new countries')}: '
              '${d.firstVisitCodes.map(YearInTravelCopy.country).join(', ')}.',
    YearSlideKind.biggestTrip => switch (d.biggestTrip) {
      null => 'No biggest trip this year.',
      final b =>
        '${b.countryCodes.length == 1 ? YearInTravelCopy.country(b.countryCodes.first) : countries(b.countryCodes.length)}, '
            '${b.nights == 0 ? 'a day trip' : YearInTravelCopy.plural(b.nights, 'night')}.',
    },
    YearSlideKind.records =>
      d.records.isEmpty
          ? '${YearInTravelCopy.plural(d.nightsAway, 'night')} away in ${d.year}.'
          : '${YearInTravelCopy.plural(d.records.length, 'record')} set in ${d.year}.',
    YearSlideKind.map =>
      '${countries(d.isHomeYear ? d.allTimeCountryCount : d.countryCount)} lit up.',
    YearSlideKind.persona => 'You travel like ${d.persona.title}.',
    YearSlideKind.nextYear => 'Planning ${d.year + 1}?',
  };
}

/// A slide drawn at full share size and scaled to fit, so the preview is
/// exactly the shared image (at beat progress [t]; 1 is the shared state).
class _SlidePreview extends StatelessWidget {
  const _SlidePreview({required this.style, required this.mapData, this.t = 1});

  final ShareCardStyle style;
  final ShareCardData mapData;
  final double t;

  @override
  Widget build(BuildContext context) {
    const f = ShareCardFormat.story;
    return AspectRatio(
      aspectRatio: f.aspectRatio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: FittedBox(
          child: SizedBox(
            width: f.width.toDouble(),
            height: f.height.toDouble(),
            child: CustomPaint(
              key: const Key('yit_slide_paint'),
              painter: RecapSlidePainter(style, mapData, t: t),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints one slide at beat progress [t].
class RecapSlidePainter extends CustomPainter {
  RecapSlidePainter(this.style, this.mapData, {this.t = 1});

  final ShareCardStyle style;
  final ShareCardData mapData;
  final double t;

  @override
  void paint(Canvas canvas, Size size) =>
      style.paint(canvas, mapData, ShareCardFormat.story, t: t);

  @override
  bool shouldRepaint(RecapSlidePainter old) =>
      old.style != style || old.mapData != mapData || old.t != t;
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
    return Padding(
      padding: margin,
      child: Material(
        color: YearSlideColors.teal,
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
                    border: Border.all(color: ShareCardColors.gold, width: 3),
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
                        YearInTravelCopy.entryTitle(year),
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
                const Icon(Icons.play_circle_fill, color: ShareCardColors.gold),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
