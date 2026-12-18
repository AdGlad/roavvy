import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../travel_timeline/country_scene_icons.dart' show flagEmoji;
import '../../../travel_timeline/trip_photos.dart' show TripPhotoThumb;
import '../../model/year_in_travel.dart';
import '../../model/year_in_travel_copy.dart';
import '../recap_choices_store.dart';
import '../recap_photos.dart';
import '../recap_player.dart' show RecapSlideHandle;
import '../recap_script.dart';
import '../recap_theme.dart';

/// The most trip cards the picker shows.
const kRecapTripOfYearMax = 6;

/// The trip units offered: the [kRecapTripOfYearMax] longest (the current
/// pick always among them), in date order.
List<YearTripUnit> recapTripOfYearOptions(
  YearInTravelData d, {
  String? pickedId,
}) {
  final byNights = [...d.trips]..sort((a, b) => b.nights.compareTo(a.nights));
  final shown = byNights.take(kRecapTripOfYearMax).toList();
  if (pickedId != null && !shown.any((u) => recapTripUnitId(u) == pickedId)) {
    for (final u in d.trips) {
      if (recapTripUnitId(u) == pickedId) {
        shown
          ..removeLast()
          ..add(u);
      }
    }
  }
  return shown..sort((a, b) => a.start.compareTo(b.start));
}

/// A trip unit's display title: its country for one country, else the
/// trip-unit titler's pick (on [YearTripUnit.title]).
String recapTripTitle(YearTripUnit u) =>
    u.countryCodes.length == 1
        ? YearInTravelCopy.country(u.countryCodes.first)
        : (u.title ??
            u.countryCodes.map(YearInTravelCopy.country).take(2).join(' & '));

/// "Trip of the year" (M349): pick a favourite from up to six trip cards.
/// It defaults to the biggest trip and becomes the share cover
/// ([RecapChoices.tripOfYear]). Skippable with the player's Skip.
class RecapTripOfYearSlide extends ConsumerWidget {
  const RecapTripOfYearSlide({
    super.key,
    required this.data,
    required this.handle,
  });

  final YearInTravelData data;
  final RecapSlideHandle handle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choices =
        ref.watch(recapChoicesProvider(data.year)).valueOrNull ??
        RecapChoices.empty;
    final selected = choices.tripOfYear(data);
    final selectedId = selected == null ? null : recapTripUnitId(selected);
    final options = recapTripOfYearOptions(
      data,
      pickedId: choices.tripOfYearId,
    );
    return ColoredBox(
      key: const Key('recap_trip_of_year_slide'),
      color: RecapColors.photoGround,
      child: SizedBox.expand(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            RecapType.margin,
            16,
            RecapType.margin,
            8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'TRIP OF THE YEAR',
                style: TextStyle(
                  color: RecapColors.gold,
                  fontSize: RecapType.label,
                  fontWeight: FontWeight.w700,
                  letterSpacing: RecapType.label * RecapType.labelTracking,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Which trip was your favourite?',
                style: TextStyle(
                  color: RecapColors.white,
                  fontFamily: RecapType.display,
                  fontSize: RecapType.heading,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'It goes on the cover of your recap card.',
                style: TextStyle(
                  color: RecapColors.soft,
                  fontSize: RecapType.body,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.builder(
                  key: const Key('recap_trip_grid'),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.95,
                  ),
                  itemCount: options.length,
                  itemBuilder: (context, i) {
                    final u = options[i];
                    final id = recapTripUnitId(u);
                    return _TripCard(
                      key: Key('recap_trip_$id'),
                      unit: u,
                      selected: id == selectedId,
                      onTap:
                          () => unawaited(
                            ref
                                .read(recapChoicesProvider(data.year).notifier)
                                .setTripOfYear(id),
                          ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                key: const Key('recap_trip_choose'),
                style: FilledButton.styleFrom(
                  backgroundColor: RecapColors.gold,
                  foregroundColor: RecapColors.navy,
                ),
                onPressed: handle.complete,
                child: const Text('That\'s the one'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TripCard extends ConsumerWidget {
  const _TripCard({
    super.key,
    required this.unit,
    required this.selected,
    required this.onTap,
  });

  final YearTripUnit unit;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photoId =
        unit.tripIds.isEmpty
            ? null
            : ref
                .watch(recapTripFirstPhotoProvider(unit.tripIds.first))
                .valueOrNull;
    final nights =
        unit.nights == 0
            ? 'Day trip'
            : YearInTravelCopy.plural(unit.nights, 'night');
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${recapTripTitle(unit)}, '
          '${YearInTravelCopy.dateRange(unit.start, unit.end)}, $nights',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: RecapColors.tile,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? RecapColors.gold : Colors.transparent,
              width: 3,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (photoId != null)
                      TripPhotoThumb(assetId: photoId, size: 400)
                    else
                      ColoredBox(
                        color: RecapColors.navyLift,
                        child: Center(
                          child: Text(
                            unit.countryCodes.take(3).map(flagEmoji).join(' '),
                            style: const TextStyle(fontSize: 28),
                          ),
                        ),
                      ),
                    if (selected)
                      const Positioned(
                        top: 6,
                        right: 6,
                        child: CircleAvatar(
                          radius: 12,
                          backgroundColor: RecapColors.gold,
                          child: Icon(
                            Icons.star,
                            size: 16,
                            color: RecapColors.navy,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recapTripTitle(unit),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: RecapColors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      [
                        YearInTravelCopy.dateRange(unit.start, unit.end),
                        nights,
                        if (unit.photoCount > 0)
                          YearInTravelCopy.plural(unit.photoCount, 'photo'),
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: RecapColors.soft,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
