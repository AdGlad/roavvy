import 'package:shared_models/shared_models.dart';

import '../../core/country_names.dart';

// M366: personal, never-guilt scan nudge copy.

const _kMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// The generic nudge when there is no trip to name.
const kGenericScanNudge = (
  title: 'Been anywhere new?',
  body: 'Scan your recent photos to find new countries.',
);

/// "Back from anywhere since Japan in October?" from the most recently ended
/// trip in [trips]. Adds the year when the trip ended in an earlier year than
/// [now]. Falls back to [kGenericScanNudge] with no trips or an unknown
/// country.
({String title, String body}) scanNudgeCopy(
  List<TripRecord> trips,
  DateTime now,
) {
  if (trips.isEmpty) return kGenericScanNudge;
  final last = trips.reduce((a, b) => b.endedOn.isAfter(a.endedOn) ? b : a);
  final name = kCountryNames[last.countryCode];
  if (name == null || name.isEmpty) return kGenericScanNudge;
  final ended = last.endedOn.toLocal();
  final month = _kMonths[ended.month - 1];
  final when = ended.year == now.year ? month : '$month ${ended.year}';
  return (
    title: 'Back from anywhere since $name in $when?',
    body: 'Scan your recent photos to add your new trips.',
  );
}
