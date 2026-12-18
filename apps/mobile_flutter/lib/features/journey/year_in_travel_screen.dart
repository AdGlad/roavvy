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
/// full-screen slides with progress segments. Tap the right of a slide (or
/// Next) to go on, the left to go back. Every slide is a share card: Share
/// sends the current one at 1080×1920, Share all sends the whole set as
/// several images.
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
  int _index = 0;
  bool _sharing = false;

  void _go(int delta, int count) {
    final next = _index + delta;
    if (next < 0) return;
    if (next >= count) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _index = next);
  }

  Future<void> _share(
    BuildContext buttonContext,
    List<YearInTravelSlideStyle> slides,
    ShareCardData mapData,
  ) async {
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
    final kinds = YearInTravelSlideStyle.slidesFor(data);
    final slides = [
      for (final k in kinds) YearInTravelSlideStyle(data, k, globe: globe),
    ];
    final mapData = YearInTravelSlideStyle.yearMapData(data);
    final index = _index.clamp(0, slides.length - 1);
    final slide = slides[index];
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final last = index == slides.length - 1;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: _ProgressSegments(count: slides.length, index: index),
        ),
        Row(
          children: [
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                YearInTravelCopy.entryTitle(data.year),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              key: const Key('yit_close'),
              tooltip: 'Close',
              color: Colors.white,
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
        Expanded(
          child: LayoutBuilder(
            builder:
                (context, constraints) => GestureDetector(
                  key: const Key('yit_slide_area'),
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    final back = d.localPosition.dx < constraints.maxWidth / 3;
                    _go(back ? -1 : 1, slides.length);
                  },
                  child: Center(
                    child: AnimatedSwitcher(
                      duration:
                          reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 250),
                      child: Semantics(
                        key: ValueKey(slide.id),
                        label:
                            'Slide ${index + 1} of ${slides.length}: '
                            '${slide.label}',
                        child: _SlidePreview(style: slide, mapData: mapData),
                      ),
                    ),
                  ),
                ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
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
                          _sharing ? null : () => _share(b, [slide], mapData),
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
                          _sharing ? null : () => _share(b, slides, mapData),
                      child: const Text('Share all'),
                    ),
              ),
              const Spacer(),
              FilledButton(
                key: const Key('yit_next'),
                style: FilledButton.styleFrom(
                  backgroundColor: ShareCardColors.gold,
                  foregroundColor: ShareCardColors.night,
                ),
                onPressed: () => _go(1, slides.length),
                child: Text(last ? 'Done' : 'Next'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Story progress: one segment per slide, filled up to the current one.
class _ProgressSegments extends StatelessWidget {
  const _ProgressSegments({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Slide ${index + 1} of $count',
      child: Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Container(
                key: Key('yit_segment_$i'),
                height: 4,
                decoration: BoxDecoration(
                  color:
                      i <= index
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A slide drawn at full share size and scaled to fit, so the preview is
/// exactly the shared image.
class _SlidePreview extends StatelessWidget {
  const _SlidePreview({required this.style, required this.mapData});

  final ShareCardStyle style;
  final ShareCardData mapData;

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
            child: CustomPaint(painter: _SlidePainter(style, mapData)),
          ),
        ),
      ),
    );
  }
}

class _SlidePainter extends CustomPainter {
  _SlidePainter(this.style, this.mapData);

  final ShareCardStyle style;
  final ShareCardData mapData;

  @override
  void paint(Canvas canvas, Size size) =>
      style.paint(canvas, mapData, ShareCardFormat.story);

  @override
  bool shouldRepaint(_SlidePainter old) =>
      old.style != style || old.mapData != mapData;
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
