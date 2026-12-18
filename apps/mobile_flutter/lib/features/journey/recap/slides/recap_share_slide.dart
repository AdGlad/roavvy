// The recap's final Share slide (M350, ADR-198 rules 5 and 7): pick a card
// (persona first), share it, earn the year's badge once, then Done.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/flag_colours.dart';
import '../../../commerce_entry/commerce_entry.dart';
import '../../../share_card/year_in_travel_style.dart';
import '../../../shared/thumbnail_channel.dart';
import '../../model/year_in_travel.dart';
import '../../model/year_in_travel_copy.dart';
import '../../year_in_travel_providers.dart' show yearInTravelProvider;
import '../recap_analytics.dart' show kRecapShareAll;
import '../recap_beat.dart';
import '../recap_script.dart';
import '../recap_share_reward.dart';
import '../recap_theme.dart';

/// The cards the Share slide offers, in this order (persona is the default).
enum RecapShareOption { persona, tripOfYear, numbers, all }

extension RecapShareOptionX on RecapShareOption {
  String get label => switch (this) {
    RecapShareOption.persona => 'Persona',
    RecapShareOption.tripOfYear => 'Trip of the year',
    RecapShareOption.numbers => 'Numbers',
    RecapShareOption.all => 'Share all',
  };

  /// The `kind` the `recap_share` analytics event carries (M352).
  String get analyticsKind => switch (this) {
    RecapShareOption.persona => RecapSlideKind.persona.name,
    RecapShareOption.tripOfYear => RecapSlideKind.tripOfYear.name,
    RecapShareOption.numbers => RecapSlideKind.numbers.name,
    RecapShareOption.all => kRecapShareAll,
  };
}

/// Pure rules for what the Share slide offers and what each option sends.
abstract final class RecapShareCards {
  /// The trip of the year: the unit holding [RecapChoices.tripOfYearId]
  /// (M349), else the biggest trip.
  static YearTripUnit? tripOfYear(YearInTravelData d, RecapChoices c) {
    final id = c.tripOfYearId;
    if (id != null) {
      for (final u in d.trips) {
        if (u.tripIds.contains(id)) return u;
      }
    }
    return d.biggestTrip;
  }

  /// The options for [d], in order: persona, trip of the year (when there
  /// is a trip), numbers (travel years), Share all.
  static List<RecapShareOption> optionsFor(
    YearInTravelData d, [
    RecapChoices c = RecapChoices.empty,
  ]) => [
    RecapShareOption.persona,
    if (tripOfYear(d, c) != null) RecapShareOption.tripOfYear,
    if (!d.isHomeYear) RecapShareOption.numbers,
    RecapShareOption.all,
  ];

  /// Share-safe assets: everything but the hero photo, which the user did
  /// not pick. A picked photo (if any) is kept.
  static RecapSlideAssets shareSafe(RecapSlideAssets a) => RecapSlideAssets(
    flags: a.flags,
    flagColours: a.flagColours,
    worldMap: a.worldMap,
    pickedPhoto: a.pickedPhoto,
  );

  /// The cards [option] shares. [story] is every story card (Share all).
  static List<YearInTravelSlideStyle> cardsFor(
    RecapShareOption option,
    YearInTravelData d, {
    RecapChoices choices = RecapChoices.empty,
    RecapSlideAssets assets = RecapSlideAssets.none,
    bool soFar = false,
    List<YearInTravelSlideStyle> story = const [],
  }) {
    final safe = shareSafe(assets);
    YearInTravelSlideStyle card(YearSlideKind k, {YearTripUnit? trip}) =>
        YearInTravelSlideStyle(d, k, assets: safe, soFar: soFar, trip: trip);
    return switch (option) {
      RecapShareOption.persona => [card(YearSlideKind.persona)],
      RecapShareOption.tripOfYear => [
        card(YearSlideKind.biggestTrip, trip: tripOfYear(d, choices)),
      ],
      RecapShareOption.numbers => [card(YearSlideKind.numbers)],
      RecapShareOption.all => [
        for (final s in story)
          YearInTravelSlideStyle(
            d,
            s.kind,
            assets: shareSafe(s.assets),
            soFar: s.soFar,
            trip: s.trip,
          ),
      ],
    };
  }
}

/// The user's recap choices for a year. Empty until M349 reads them from
/// `RecapChoicesStore`; override in tests.
final recapShareChoicesProvider = FutureProvider.family<RecapChoices, int>(
  (ref, year) async => RecapChoices.empty,
);

/// The first photo the user picked for [year], read through the PhotoKit
/// thumbnail bridge. Null when none was picked or it cannot be read: cards
/// then draw a flag colour field.
final recapPickedPhotoProvider = FutureProvider.family<ui.Image?, int>((
  ref,
  year,
) async {
  final choices = await ref.watch(recapShareChoicesProvider(year).future);
  if (choices.pickedPhotoIds.isEmpty) return null;
  try {
    final bytes = await const ThumbnailChannel().getThumbnail(
      choices.pickedPhotoIds.first,
      size: 1080,
    );
    if (bytes == null) return null;
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
});

/// Flag colours for the trip of the year's main country (its card's colour
/// field when no photo was picked).
final recapTripOfYearColoursProvider =
    FutureProvider.family<Map<String, List<Color>>, int>((ref, year) async {
      final data = await ref.watch(yearInTravelProvider(year).future);
      final choices = await ref.watch(recapShareChoicesProvider(year).future);
      final code =
          RecapShareCards.tripOfYear(data, choices)?.countryCodes.firstOrNull;
      if (code == null) return const {};
      try {
        final c = await flagColours(code);
        return c == null ? const {} : {code: c};
      } catch (_) {
        return const {};
      }
    });

/// Sends [cards] for [option]; completes when the share sheet returns.
typedef RecapShareSend =
    Future<void> Function(
      BuildContext button,
      RecapShareOption option,
      List<YearInTravelSlideStyle> cards,
    );

/// The final slide: card choices (persona selected), a Share button and,
/// after a share and only with commerce on (ADR-180), a tee offer.
class RecapShareSlide extends ConsumerStatefulWidget {
  const RecapShareSlide({
    super.key,
    required this.data,
    required this.onShare,
    this.choices = RecapChoices.empty,
    this.assets = RecapSlideAssets.none,
    this.soFar = false,
    this.story = const [],
    this.shared = false,
  });

  final YearInTravelData data;
  final RecapChoices choices;

  /// Assets for the cards (made share-safe here).
  final RecapSlideAssets assets;
  final bool soFar;

  /// Every story card, for Share all.
  final List<YearInTravelSlideStyle> story;
  final RecapShareSend onShare;

  /// True once a recap card has been shared (shows the tee offer).
  final bool shared;

  @override
  ConsumerState<RecapShareSlide> createState() => _RecapShareSlideState();
}

class _RecapShareSlideState extends ConsumerState<RecapShareSlide> {
  RecapShareOption _selected = RecapShareOption.persona;
  bool _busy = false;

  List<YearInTravelSlideStyle> _cards(RecapShareOption o) =>
      RecapShareCards.cardsFor(
        o,
        widget.data,
        choices: widget.choices,
        assets: widget.assets,
        soFar: widget.soFar,
        story: widget.story,
      );

  Future<void> _share(BuildContext button) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onShare(button, _selected, _cards(_selected));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = RecapShareCards.optionsFor(widget.data, widget.choices);
    final trip = RecapShareCards.tripOfYear(widget.data, widget.choices);
    final tee = widget.shared && trip != null && CommerceEntry.isAvailable(ref);
    return Container(
      key: const Key('recap_share_slide'),
      color: RecapColors.navy,
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SHARE YOUR YEAR',
            style: TextStyle(
              color: RecapColors.soft,
              fontSize: 13,
              letterSpacing: 1.8,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Pick a card for your ${widget.data.year}',
            style: const TextStyle(
              color: RecapColors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: LayoutBuilder(
              builder: (context, c) {
                const gap = 8.0;
                final n = options.length;
                final w = ((c.maxWidth - gap * (n - 1)) / n).clamp(40.0, 140.0);
                final h = (w * 16 / 9).clamp(0.0, c.maxHeight - 28);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < n; i++) ...[
                      if (i > 0) const SizedBox(width: gap),
                      _tile(options[i], h * 9 / 16, h),
                    ],
                  ],
                );
              },
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Builder(
                  builder:
                      (b) => FilledButton.icon(
                        key: const Key('recap_share_send'),
                        style: FilledButton.styleFrom(
                          backgroundColor: RecapColors.gold,
                          foregroundColor: RecapColors.navy,
                        ),
                        onPressed: _busy ? null : () => _share(b),
                        icon: const Icon(Icons.ios_share, size: 18),
                        label: Text(
                          _selected == RecapShareOption.all
                              ? 'Share all'
                              : 'Share ${_selected.label.toLowerCase()}',
                        ),
                      ),
                ),
              ),
            ],
          ),
          if (tee) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              key: const Key('recap_share_tee'),
              style: TextButton.styleFrom(foregroundColor: RecapColors.white),
              onPressed:
                  () => unawaited(
                    CommerceEntry.openSignatureTee(
                      context,
                      trip.countryCodes.first,
                    ),
                  ),
              icon: const Icon(Icons.checkroom, size: 18),
              label: Text(
                'Wear ${YearInTravelCopy.country(trip.countryCodes.first)}',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tile(RecapShareOption o, double w, double h) {
    final selected = o == _selected;
    final cards =
        o == RecapShareOption.all
            ? const <YearInTravelSlideStyle>[]
            : _cards(o);
    return Semantics(
      button: true,
      selected: selected,
      label: o.label,
      excludeSemantics: true,
      child: GestureDetector(
        key: Key('recap_share_option_${o.name}'),
        onTap: () => setState(() => _selected = o),
        child: SizedBox(
          width: w,
          child: Column(
            children: [
              Container(
                width: w,
                height: h,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected ? RecapColors.gold : RecapColors.tile,
                    width: selected ? 3 : 1,
                  ),
                  color: RecapColors.navyLift,
                ),
                clipBehavior: Clip.antiAlias,
                child:
                    cards.isEmpty
                        ? Center(
                          child: Icon(
                            Icons.collections,
                            color: RecapColors.white,
                            size: w * 0.35,
                          ),
                        )
                        : CustomPaint(painter: _CardPreview(cards.first)),
              ),
              const SizedBox(height: 6),
              Text(
                o.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? RecapColors.gold : RecapColors.soft,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A card drawn at 1080×1920 and scaled into its tile: exactly what shares.
class _CardPreview extends CustomPainter {
  _CardPreview(this.style);

  final YearInTravelSlideStyle style;

  static const _card = Size(1080, 1920);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _card.width, size.height / _card.height);
    style.paintSlide(canvas, _card, share: true);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CardPreview old) => old.style != style;
}

/// "{year} in Travel unlocked · +30 XP", played as a beat after the share
/// sheet returns (M350). Tap to dismiss.
class RecapShareUnlockBeat extends StatelessWidget {
  const RecapShareUnlockBeat({super.key, required this.unlock, this.onDismiss});

  final RecapShareUnlock unlock;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => RecapBeat(
    kind: RecapBeatKind.reveal,
    event: RecapBeatEvent.countUpLands,
    builder:
        (context, t) => Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: 0.85 + 0.15 * t,
            child: GestureDetector(
              key: const Key('recap_share_unlock'),
              onTap: onDismiss,
              child: Semantics(
                liveRegion: true,
                label:
                    'Badge unlocked: ${unlock.badge.title}. '
                    'Plus ${unlock.xp} XP.',
                excludeSemantics: true,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
                  decoration: BoxDecoration(
                    color: RecapColors.navy,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: RecapColors.gold, width: 2),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('🏅', style: TextStyle(fontSize: 28)),
                      const SizedBox(width: 10),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            unlock.badge.title,
                            style: const TextStyle(
                              color: RecapColors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            'Badge unlocked  ·  +${(unlock.xp * t).round()} XP',
                            style: const TextStyle(
                              color: RecapColors.gold,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
  );
}
