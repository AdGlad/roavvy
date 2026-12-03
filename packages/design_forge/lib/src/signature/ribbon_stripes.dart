import 'dart:math' as math;
import 'dart:typed_data';

/// One vertical stripe of a service ribbon: a colour (`0xAARRGGBB`) and its
/// width as a fraction of the ribbon.
typedef RibbonStripe = ({int colour, double width});

/// A country's service ribbon from its flag (M245): the flag's main colours
/// as symmetric vertical stripes, like a medal ribbon. Pure Dart, so tests
/// see exactly what the renderer draws.
///
/// The biggest colour is the centre stripe; the next ones flank it outward
/// in order of area, so the edges carry the smallest colour. Widths follow
/// each colour's share of the flag, evened out so a small colour still
/// reads as a stripe.
abstract final class RibbonStripes {
  /// Colours under this share of the flag are details (emblems, edges),
  /// not stripes.
  static const double minShare = 0.04;

  /// Most colours a ribbon takes.
  static const int maxColours = 4;

  /// Colours closer than this (RGB distance, 0..441) are one colour.
  static const double mergeDistance = 60;

  /// The flag's main colours, biggest first, with their shares, from
  /// straight (non-premultiplied) RGBA pixels. Transparent pixels (a
  /// pennant's surround) don't count.
  static List<({int colour, double share})> colours(Uint8List rgba) {
    // Bucket at 4 bits per channel, keeping each bucket's real average.
    final count = <int, int>{};
    final sums = <int, List<int>>{};
    var total = 0;
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      if (rgba[i + 3] < 200) continue;
      final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
      final key = (r >> 4) << 8 | (g >> 4) << 4 | (b >> 4);
      count[key] = (count[key] ?? 0) + 1;
      final s = sums.putIfAbsent(key, () => [0, 0, 0]);
      s[0] += r;
      s[1] += g;
      s[2] += b;
      total++;
    }
    if (total == 0) return const [];

    // Biggest buckets first; each joins the nearest kept colour or starts
    // a new one.
    final keys = count.keys.toList()
      ..sort((a, b) {
        final c = count[b]!.compareTo(count[a]!);
        return c != 0 ? c : a.compareTo(b);
      });
    final kept = <List<int>>[]; // [rSum, gSum, bSum, n]
    for (final k in keys) {
      final n = count[k]!;
      final s = sums[k]!;
      final r = s[0] / n, g = s[1] / n, b = s[2] / n;
      List<int>? into;
      var best = mergeDistance;
      for (final c in kept) {
        final d = _dist(r, g, b, c[0] / c[3], c[1] / c[3], c[2] / c[3]);
        if (d < best) {
          best = d;
          into = c;
        }
      }
      if (into == null) {
        kept.add([s[0], s[1], s[2], n]);
      } else {
        into[0] += s[0];
        into[1] += s[1];
        into[2] += s[2];
        into[3] += n;
      }
    }
    kept.sort((a, b) => b[3].compareTo(a[3]));
    return [
      for (final c in kept.take(maxColours))
        if (c[3] / total >= minShare)
          (
            colour: 0xFF000000 |
                (c[0] ~/ c[3]) << 16 |
                (c[1] ~/ c[3]) << 8 |
                (c[2] ~/ c[3]),
            share: c[3] / total,
          ),
    ];
  }

  /// The ribbon's stripes, left to right, widths summing to 1.
  static List<RibbonStripe> stripes(Uint8List rgba) {
    final cs = colours(rgba);
    if (cs.isEmpty) return const [];
    if (cs.length == 1) return [(colour: cs.first.colour, width: 1.0)];
    // Even the widths out: a 5% colour still shows as a stripe.
    final w = [for (final c in cs) 0.35 + c.share];
    final out = <RibbonStripe>[];
    for (var i = cs.length - 1; i >= 1; i--) {
      out.add((colour: cs[i].colour, width: w[i] / 2));
    }
    out.add((colour: cs[0].colour, width: w[0]));
    for (var i = 1; i < cs.length; i++) {
      out.add((colour: cs[i].colour, width: w[i] / 2));
    }
    final sum = out.fold<double>(0, (a, s) => a + s.width);
    return [for (final s in out) (colour: s.colour, width: s.width / sum)];
  }

  static double _dist(
          double r1, double g1, double b1, double r2, double g2, double b2) =>
      math.sqrt((r1 - r2) * (r1 - r2) +
          (g1 - g2) * (g1 - g2) +
          (b1 - b2) * (b1 - b2));
}
