import 'dart:math';

import 'package:intl/intl.dart';
import 'package:shared_models/shared_models.dart';

import '../../../core/country_names.dart';
import '../../cards/title_generation/rule_based_title_generator.dart';
import '../../cards/title_generation/title_generation_models.dart';
import 'journey_model.dart';

/// Titles multi-country trip units (M334) with the existing
/// [RuleBasedTitleGenerator], following the title-generation rules:
///
/// * never a single country's name for a multi-country unit;
/// * titles vary: each unit is seeded from its first trip, so a unit keeps
///   its title across rebuilds while different units get different picks,
///   and a title already used on the path is avoided when another fits.
///
/// One instance titles one path build ([used] is per build).
class TripUnitTitler {
  final Set<String> used = {};

  static final _countryNames = kCountryNames.values.toSet();

  String call(List<TripRecord> trips) {
    final codes = <String>[];
    for (final t in trips) {
      final cc = t.countryCode.toUpperCase();
      if (!codes.contains(cc)) codes.add(cc);
    }
    final request = TitleGenerationRequest(
      countryCodes: codes,
      countryNames: [for (final c in codes) kCountryNames[c] ?? c],
      regionNames: [
        for (final c in codes)
          if (kCountryContinent[c] != null) kCountryContinent[c]!,
      ],
      startYear: trips.first.startedOn.year,
      endYear: trips.last.endedOn.year,
      cardType: CardTemplateType.grid,
    );
    final seed = _stableSeed(trips.first.id);
    String? first;
    for (var attempt = 0; attempt < 12; attempt++) {
      final title = RuleBasedTitleGenerator(
        random: Random(seed + attempt * 7919),
      ).titleFor(request);
      if (codes.length > 1 && _countryNames.contains(title)) continue;
      first ??= title;
      if (used.add(title)) return title;
    }
    return first ?? defaultTripUnitTitle(trips);
  }

  /// FNV-1a over the code units: stable across runs and Dart versions.
  static int _stableSeed(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0x7fffffff;
    }
    return h;
  }
}

final _monthYear = DateFormat('MMM yyyy');

/// "2 weeks · 3 countries · Jun 2024" under a unit's title.
String tripUnitSubtitle(JourneyTripUnit unit) {
  final days =
      DateTime(unit.end.year, unit.end.month, unit.end.day)
          .difference(
            DateTime(unit.start.year, unit.start.month, unit.start.day),
          )
          .inDays +
      1;
  final length = switch (days) {
    1 => '1 day',
    < 14 => '$days days',
    < 60 => '${(days / 7).round()} weeks',
    _ => '${(days / 30).round()} months',
  };
  final n = unit.countryCodes.length;
  return '$length · $n countries · ${_monthYear.format(unit.start)}';
}
