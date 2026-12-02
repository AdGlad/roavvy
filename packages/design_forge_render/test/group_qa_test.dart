import 'dart:typed_data';

import 'package:design_forge/design_forge.dart';
import 'package:design_forge_render/design_forge_render.dart';
import 'package:flutter_test/flutter_test.dart';

/// M240 — the pair checks generalised to K countries.
const _w = 120, _h = 100;

/// K flags side by side, flag i filling [edges][i]..[edges][i+1] (pixels),
/// each as horizontal bands of the given colours (top to bottom). Pixels
/// within [gap] of an inner edge stay bare.
Uint8List _group(List<List<List<int>>> flags, List<int> edges, {int gap = 0}) {
  final px = Uint8List(_w * _h * 4);
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      var i = 0;
      while (i < flags.length - 1 && x >= edges[i + 1]) {
        i++;
      }
      if (x < edges.first || x >= edges.last) continue;
      final inner = edges.sublist(1, edges.length - 1);
      if (inner.any((e) => (x - e).abs() < gap)) continue;
      final bands = flags[i];
      final c = bands[y * bands.length ~/ _h];
      final j = (y * _w + x) * 4;
      px[j] = c[0];
      px[j + 1] = c[1];
      px[j + 2] = c[2];
      px[j + 3] = 255;
    }
  }
  return px;
}

const _red = [206, 17, 38], _white = [255, 255, 255];
const _yellow = [252, 209, 22], _blue = [0, 56, 147];
const _green = [0, 146, 70];

/// Greece-ish, Italy-ish, Spain-ish stand-ins.
const _a = [_blue, _white, _blue], _b = [_green, _white, _red];
const _c = [_red, _yellow, _red];

void main() {
  test('three distinct, equal flags pass', () {
    final r = GroupQa.analyse(_group([_a, _b, _c], [0, 40, 80, 120]), _w, _h,
        count: 3);
    expect(r.status, QaStatus.pass, reason: '${r.toJson()}');
    final m = r.metrics['group'] as Map;
    expect(m['count'], 3);
    for (final s in m['shares'] as List) {
      expect(s, closeTo(1 / 3, 0.01));
    }
    expect(m['seamDistance'], hasLength(2));
  });

  test('a look-alike neighbour warns at its seam only', () {
    final r = GroupQa.analyse(_group([_a, _c, _c], [0, 40, 80, 120]), _w, _h,
        count: 3);
    final seams = r.soft.where((f) => f.code == 'group_seam').toList();
    expect(seams, hasLength(1));
    expect(seams.single.message, contains('Seam 2'));
    expect(r.status, QaStatus.warn);
  });

  test('a drawn channel between look-alikes is legible', () {
    final r = GroupQa.analyse(
        _group([_c, _c, _c], [0, 40, 80, 120], gap: 2), _w, _h,
        count: 3);
    expect(r.soft.map((f) => f.code), isNot(contains('group_seam')));
  });

  test('an undersized country is unbalanced', () {
    // No geometry: equal strips; the first holds only 20 of 100 inked px.
    final r = GroupQa.analyse(_group([_a, _b, _c], [20, 40, 80, 120]), _w, _h,
        count: 3);
    final f = r.soft.where((f) => f.code == 'group_balance').toList();
    expect(f, isNotEmpty);
    expect(f.first.message, contains('#1'));
  });

  test('the seams and regions follow reported geometry', () {
    // Strips at 0..20, 20..70, 70..120 px: unbalanced by thirds, but the
    // geometry says so, so the seams are judged where they really are.
    final px = _group([_a, _b, _c], [0, 20, 70, 120]);
    List<(double, double)> rect(double l, double r) =>
        [(l, 0), (r, 0), (r, 1), (l, 1)];
    final g = PairGeometry.group(const [], [
      GroupRegion(slot: 0, code: 'gr', clips: [rect(0, 20 / _w)]),
      GroupRegion(slot: 1, code: 'it', clips: [rect(20 / _w, 70 / _w)]),
      GroupRegion(slot: 2, code: 'es', clips: [rect(70 / _w, 1)]),
    ]);
    final r = GroupQa.analyse(px, _w, _h, geometry: g, count: 3);
    final m = r.metrics['group'] as Map;
    final shares = (m['shares'] as List).cast<double>();
    expect(shares[0], closeTo(20 / 120, 0.01));
    expect(shares[1], closeTo(50 / 120, 0.01));
    for (final d in m['seamDistance'] as List) {
      expect(d, greaterThan(PairQa.minSeamDistance));
    }
    expect(r.soft.where((f) => f.code == 'group_balance'), isNotEmpty);
  });

  test('geometry for another count is used for emblems only', () {
    final g = PairGeometry(crops: const [], seam: PairSeam.vertical(0.3));
    final r = GroupQa.analyse(_group([_a, _b, _c], [0, 40, 80, 120]), _w, _h,
        geometry: g, count: 3);
    final m = r.metrics['group'] as Map;
    expect(m['shares'], hasLength(3));
    expect(m['seamDistance'], hasLength(2));
  });

  test('at K = 2 the shares match the pair check', () {
    final px = _group([_a, _c], [0, 48, 120]);
    final shares = GroupQa.regionShares(px, _w, _h,
        count: 2, seams: [PairSeam.vertical(0.5)]);
    final left = PairQa.leftShare(px, _w, _h, PairSeam.vertical(0.5));
    expect(shares!.first, closeTo(left!, 1e-9));
  });

  test('the reversed order failing is a hard finding', () {
    const failing = QaReport(
        hard: [QaFinding('pair_emblem', 'MX shows only 10%')],
        soft: [],
        metrics: {});
    final f = GroupQa.reverseFinding('es,it,gr', failing);
    expect(f!.code, 'group_reverse');
    expect(f.message, contains('ES,IT,GR'));
    const ok = QaReport(hard: [], soft: [], metrics: {});
    expect(GroupQa.reverseFinding('es,it,gr', ok), isNull);
  });
}
