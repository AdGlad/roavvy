// M239: Shared Heart and Twin Hearts take any number of countries, but at
// two countries the geometry must stay exactly what it was. The fixture
// test/fixtures/heart_pair_k2.json was recorded from the two-country layout
// before M239 (record again only on purpose: HEART_PAIR_RECORD=1).
import 'dart:convert';
import 'dart:io';

import 'package:design_forge/design_forge.dart';
import 'package:test/test.dart';

const _pairs = [
  ('us', 'co'),
  ('fr', 'it'),
  ('mx', 'pt'),
  ('jp', 'kr'),
  ('np', 'ch'),
  ('id', 'mc'),
  ('ve', 'pr'),
  ('gb', 'br'),
];

const _params = {
  'default': HeartPair(),
  'shared_pack': HeartPair(
      heartScale: 0.8, seamCurve: 0.35, squeeze: 0.35, hatchWidth: 0.065),
  'shared_lean': HeartPair(seamPosition: 0.42, seamCurve: -0.6, seamLean: 0.4),
  'twin_default': HeartPair(layout: HeartPair.twin),
  'twin_pack':
      HeartPair(layout: HeartPair.twin, heartScale: 1.0, gap: -0.02, tilt: 7),
  'twin_wide': HeartPair(layout: HeartPair.twin, gap: 0.1, tilt: -11),
};

List<double> _rect(HeartRect r) => [r.left, r.top, r.width, r.height];
List<List<double>> _pts(List<(double, double)> p) => [
      for (final (x, y) in p) [x, y]
    ];

Map<String, Object?> _dump(HeartPairLayout l) => {
      'w': l.width,
      'h': l.height,
      'gap': l.gap,
      'seam': _pts(l.seam),
      'slots': [
        for (final s in l.slots)
          {
            'slot': s.slot,
            'code': s.code,
            // The outline itself is heartPolygon(heartBox).
            'heartPoints': s.heart.length,
            'heartBox': _rect(s.heartBox),
            'pivot': [s.pivot.$1, s.pivot.$2],
            'rot': s.rotationDeg,
            'region': s.region == null ? null : _pts(s.region!),
            'fitBox': _rect(s.fitBox),
            'visibleBox': _rect(s.visibleBox),
            'flagDest': _rect(s.flagDest),
          }
      ],
    };

Map<String, Object?> _all() => {
      for (final MapEntry(key: name, value: p) in _params.entries)
        for (final (a, b) in _pairs)
          '$name:$a+$b': _dump(HeartPairLayout.compute(p,
              width: p.isTwin ? 1250 : 1000, height: 1000, a: a, b: b)),
    };

void main() {
  final file = File('test/fixtures/heart_pair_k2.json');
  test('two countries: the layout is exactly the pre-M239 one', () {
    if (Platform.environment['HEART_PAIR_RECORD'] == '1') {
      file.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode(_all()));
    }
    final want = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final got = jsonDecode(jsonEncode(_all())) as Map<String, Object?>;
    expect(got.keys, want.keys);
    for (final k in want.keys) {
      expect(got[k], want[k], reason: k);
    }
  });
}
