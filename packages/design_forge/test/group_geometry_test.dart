import 'package:design_forge/design_forge.dart';
import 'package:test/test.dart';

/// M240 — group geometry: K regions and the K − 1 seams traced between them.
List<(double, double)> _rect(double l, double t, double r, double b) =>
    [(l, t), (r, t), (r, b), (l, b)];

GroupRegion _region(int slot, List<(double, double)> poly,
        [List<(double, double)>? clip]) =>
    GroupRegion(
        slot: slot, code: 'c$slot', clips: [poly, if (clip != null) clip]);

void main() {
  test('a region is the intersection of its clips', () {
    final r = _region(0, _rect(0, 0, 0.6, 1), _rect(0.2, 0, 1, 0.5));
    expect(r.intervalsAt(0.25), [(0.2, 0.6)]);
    expect(r.intervalsAt(0.75), isEmpty);
    expect(r.contains(0.3, 0.25), isTrue);
    expect(r.contains(0.1, 0.25), isFalse);
  });

  test('three touching strips: two seams where each next region begins', () {
    final regions = [
      _region(0, _rect(0.1, 0.1, 0.4, 0.9)),
      _region(1, _rect(0.4, 0.1, 0.7, 0.9)),
      _region(2, _rect(0.7, 0.1, 0.9, 0.9)),
    ];
    final g = PairGeometry.group(const [], regions);
    expect(g.count, 3);
    expect(g.seams, hasLength(2));
    expect(g.seam, same(g.seams.first));
    expect(g.seams[0].xAt(0.5), closeTo(0.4, 1e-9));
    expect(g.seams[1].xAt(0.5), closeTo(0.7, 1e-9));
    expect(g.seams.every((s) => s.gap == 0), isTrue);
  });

  test('a later region drawn over the one before: its edge is the seam', () {
    final seams = PairGeometry.seamsFromRegions([
      _region(0, _rect(0, 0, 0.6, 1)),
      _region(1, _rect(0.5, 0, 1, 1)),
    ]);
    expect(seams.single.xAt(0.3), closeTo(0.5, 1e-9));
  });

  test('separate regions: the seam runs mid-channel and reports the gap', () {
    final seams = PairGeometry.seamsFromRegions([
      _region(0, _rect(0, 0, 0.3, 1)),
      _region(1, _rect(0.35, 0, 0.65, 1)),
      _region(2, _rect(0.7, 0, 1, 1)),
    ]);
    expect(seams, hasLength(2));
    expect(seams[0].xAt(0.5), closeTo(0.325, 1e-9));
    expect(seams[0].gap, closeTo(0.05, 1e-9));
  });

  test('neighbours on different rows have no seam', () {
    final seams = PairGeometry.seamsFromRegions([
      _region(0, _rect(0, 0, 0.5, 0.4)),
      _region(1, _rect(0.5, 0, 1, 0.4)),
      _region(2, _rect(0, 0.6, 1, 1)),
    ]);
    expect(seams, hasLength(1));
  });

  test('a pair geometry keeps its single seam', () {
    final g = PairGeometry(crops: const [], seam: PairSeam.vertical(0.5));
    expect(g.seams, hasLength(1));
    expect(g.regions, isNull);
    expect(const PairGeometry(crops: []).seams, isEmpty);
  });
}
