import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_models/shared_models.dart';

import '../../../share_card/year_in_travel_style.dart';
import '../../../travel_timeline/country_scene_icons.dart' show flagEmoji;
import '../../../travel_timeline/trip_photos.dart' show TripPhotoThumb;
import '../../model/year_in_travel.dart';
import '../../model/year_in_travel_copy.dart';
import '../recap_photos.dart';
import '../recap_player.dart' show RecapSlideHandle;
import '../recap_theme.dart';

/// The year's trips in [code] (date ranges, oldest first) from [trips].
List<(DateTime, DateTime)> recapCountryTripDates(
  List<TripRecord> trips,
  String code,
) => [
  for (final t in trips)
    if (t.countryCode.toUpperCase() == code) (t.startedOn, t.endedOn),
];

/// Fallback from the year's trip units when trip records aren't loaded.
List<(DateTime, DateTime)> _unitDates(YearInTravelData d, String code) => [
  for (final u in d.trips)
    if (u.countryCodes.contains(code)) (u.start, u.end),
];

/// "Flip a flag" on Where you went (M349): each painted flag gets a tap
/// target; tapping flips it over to that country's trip dates and first
/// photo. The story pauses while a flag is open ([RecapSlideHandle.hold]);
/// tapping the card or outside it closes it.
class RecapFlipFlags extends ConsumerStatefulWidget {
  const RecapFlipFlags({
    super.key,
    required this.style,
    required this.handle,
    required this.child,
  });

  /// The Where you went slide whose flags get tap targets.
  final YearInTravelSlideStyle style;
  final RecapSlideHandle handle;

  /// The painted slide.
  final Widget child;

  @override
  ConsumerState<RecapFlipFlags> createState() => _RecapFlipFlagsState();
}

class _RecapFlipFlagsState extends ConsumerState<RecapFlipFlags> {
  String? _open;
  Size? _size;
  List<(String, Rect)> _targets = const [];

  void _flip(String? code) {
    if (_open == code) return;
    setState(() => _open = code);
    widget.handle.hold(code != null);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        if (size != _size) {
          _size = size;
          _targets = widget.style.flagTargets(size);
        }
        final open = _open;
        return Stack(
          children: [
            Positioned.fill(child: widget.child),
            for (final (code, rect) in _targets)
              Positioned.fromRect(
                // At least a 44 pt target around each flag.
                rect: Rect.fromCenter(
                  center: rect.center,
                  width: math.max(44, rect.width),
                  height: math.max(44, rect.height),
                ),
                child: Semantics(
                  button: true,
                  label: 'Flip ${YearInTravelCopy.country(code)}',
                  child: GestureDetector(
                    key: Key('recap_flag_$code'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _flip(code),
                  ),
                ),
              ),
            if (open != null) ...[
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('recap_flip_barrier'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _flip(null),
                  child: const ColoredBox(color: RecapColors.scrim),
                ),
              ),
              Center(
                child: GestureDetector(
                  onTap: () => _flip(null),
                  child: _FlipCard(
                    key: ValueKey('recap_flip_$open'),
                    data: widget.style.data,
                    code: open,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _FlipCard extends ConsumerWidget {
  const _FlipCard({super.key, required this.data, required this.code});

  final YearInTravelData data;
  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
      builder: (context, t, _) {
        final angle = (1 - t) * math.pi;
        final back = angle < math.pi / 2;
        return Transform(
          alignment: Alignment.center,
          transform:
              Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..rotateY(back ? angle : angle - math.pi),
          child: SizedBox(
            width: 280,
            height: 340,
            child: back ? _back(ref) : _front(),
          ),
        );
      },
    );
  }

  Widget _front() => DecoratedBox(
    decoration: BoxDecoration(
      color: RecapColors.navyLift,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Center(
      child: Text(flagEmoji(code), style: const TextStyle(fontSize: 96)),
    ),
  );

  Widget _back(WidgetRef ref) {
    final trips =
        ref.watch(recapYearTripsProvider(data.year)).valueOrNull ?? const [];
    final records = recapCountryTripDates(trips, code);
    final dates = records.isNotEmpty ? records : _unitDates(data, code);
    final photo =
        ref
            .watch(
              recapCountryFirstPhotoProvider((year: data.year, code: code)),
            )
            .valueOrNull;
    return Container(
      key: const Key('recap_flip_card'),
      decoration: BoxDecoration(
        color: RecapColors.navy,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: RecapColors.gold, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child:
                photo != null
                    ? TripPhotoThumb(
                      key: Key('recap_flip_photo_$photo'),
                      assetId: photo,
                      size: 600,
                    )
                    : ColoredBox(
                      color: RecapColors.navyLift,
                      child: Center(
                        child: Text(
                          flagEmoji(code),
                          style: const TextStyle(fontSize: 72),
                        ),
                      ),
                    ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  YearInTravelCopy.country(code),
                  style: const TextStyle(
                    color: RecapColors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  dates.isEmpty
                      ? 'This year'
                      : dates
                          .take(3)
                          .map((d) => YearInTravelCopy.dateRange(d.$1, d.$2))
                          .join(' · '),
                  key: const Key('recap_flip_dates'),
                  style: const TextStyle(color: RecapColors.soft, fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
