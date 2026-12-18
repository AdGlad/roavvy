// What the recap slides draw besides the numbers (M348): bundled flags and
// their colours, the bundled world outlines, and the biggest trip's hero
// photo through the existing PhotoKit thumbnail path. Nothing is generated
// and nothing comes from the network.

import 'dart:ui' as ui;

import 'package:country_lookup/country_lookup.dart' show CountryPolygon;
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/flag_colours.dart';
import '../../../core/providers.dart' show polygonsProvider;
import '../../cards/flag_tile_renderer.dart';
import '../../scan/hero_providers.dart' show heroImageRepositoryProvider;
import '../../share_card/year_in_travel_style.dart';
import '../../shared/thumbnail_channel.dart';
import '../year_in_travel_providers.dart';

/// Flag image size in pixels: the 44 pt circle on the 1080 px share card is
/// about 122 px.
const double kRecapFlagPx = 160;

/// The bundled country outlines for the route and places maps, or null
/// without polygons (tests, dev entrypoints): the maps then draw a grid.
final recapWorldMapProvider = Provider<RecapWorldMap?>((ref) {
  List<CountryPolygon> polygons;
  try {
    polygons = ref.watch(polygonsProvider);
  } catch (_) {
    return null;
  }
  return polygons.isEmpty ? null : RecapWorldMap(polygons);
});

/// Flags for the year's countries, and the biggest trip's flag colours.
final recapFlagAssetsProvider = FutureProvider.family<RecapSlideAssets, int>((
  ref,
  year,
) async {
  final data = await ref.watch(yearInTravelProvider(year).future);
  final cache = FlagImageCache(maxEntries: 64);
  final flags = <String, ui.Image>{};
  final codes = {
    ...data.countryCodes.take(24),
    ...?data.biggestTrip?.countryCodes.take(6),
  };
  for (final code in codes) {
    final img = await FlagTileRenderer.loadSvgToCache(
      code,
      kRecapFlagPx,
      cache,
    );
    if (img != null) flags[code] = img;
  }
  final colours = <String, List<Color>>{};
  final main = data.biggestTrip?.countryCodes.first;
  if (main != null) {
    final c = await flagColours(main);
    if (c != null) colours[main] = c;
  }
  return RecapSlideAssets(flags: flags, flagColours: colours);
});

/// The biggest trip's hero photo (the existing hero picks, M89/M90), for the
/// screen only. Null when there is none or it cannot be read.
final recapHeroPhotoProvider = FutureProvider.family<ui.Image?, int>((
  ref,
  year,
) async {
  final data = await ref.watch(yearInTravelProvider(year).future);
  final ids = data.biggestTrip?.tripIds ?? const <String>[];
  if (ids.isEmpty) return null;
  try {
    final hero = await ref
        .watch(heroImageRepositoryProvider)
        .getBestHeroFromTrips(ids);
    if (hero == null) return null;
    final bytes = await const ThumbnailChannel().getThumbnail(
      hero.assetId,
      size: 1080,
    );
    if (bytes == null) return null;
    final codec = await ui.instantiateImageCodec(bytes);
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
});
