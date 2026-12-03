import 'dart:math' as math;

import '../determinism/deterministic_rng.dart';
import '../recipe/design_recipe.dart';
import '../recipe/flag_grid.dart';
import '../recipe/split_pair.dart' show canvasAspectOf;

/// One flag's cell in a [FlagGridLayout]: the box (canvas pixels, before
/// [rotationDeg] about its centre) and the country.
class FlagGridCell {
  const FlagGridCell({
    required this.index,
    required this.code,
    required this.row,
    required this.column,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.rotationDeg,
  });

  final int index;
  final String code;
  final int row;
  final int column;
  final double left;
  final double top;
  final double width;
  final double height;
  final double rotationDeg;

  double get right => left + width;
  double get bottom => top + height;
  double get centreX => left + width / 2;
  double get centreY => top + height / 2;
}

/// The geometry of a [FlagGrid] design (M244): one equal cell per country,
/// in list order, in rows that wrap; a short last row centred. Pure Dart, so
/// tests and QA see exactly what the renderer draws.
class FlagGridLayout {
  const FlagGridLayout({
    required this.width,
    required this.height,
    required this.columns,
    required this.rows,
    required this.cells,
  });

  final double width;
  final double height;
  final int columns;
  final int rows;
  final List<FlagGridCell> cells;

  /// How much smaller cells may get to buy a wider grid: the widest column
  /// count whose cells are at least this fraction of the biggest possible.
  /// Keeps three flags as two-and-one rather than a stacked list.
  static const double widthPreference = 0.88;

  /// The column count (1..[maxColumns]) for [n] equal cells on a [w]×[h]
  /// area: the widest whose cells are within [widthPreference] of the
  /// biggest any column count allows.
  static int bestColumns(int n, double w, double h, int maxColumns, double gap,
      double cellAspect) {
    final top = math.min(n, maxColumns);
    final sizes = [
      for (var c = 1; c <= top; c++)
        _cellWidth(c, (n / c).ceil(), w, h, gap, cellAspect),
    ];
    final biggest = sizes.reduce(math.max);
    for (var c = top; c >= 1; c--) {
      if (sizes[c - 1] >= biggest * widthPreference - 1e-9) return c;
    }
    return 1;
  }

  /// The cell width for [c] columns and [r] rows: cells plus a gap between
  /// neighbours (none outside the grid).
  static double _cellWidth(
      int c, int r, double w, double h, double gap, double aspect) {
    final byW = w / (c + (c - 1) * gap);
    final cellH = 1 / aspect;
    final byH = h / (r * cellH + (r - 1) * gap);
    return math.min(byW, byH);
  }

  static FlagGridLayout compute(
    FlagGrid g, {
    required double width,
    required double height,
    required List<String> codes,
    int seed = 1,
  }) {
    final n = codes.length;
    if (n == 0) {
      return FlagGridLayout(
          width: width, height: height, columns: 0, rows: 0, cells: const []);
    }
    final gap = g.gap.clamp(0.0, 1.0);
    final aspect = g.cellAspect.clamp(0.5, 6.0);
    final aw = width * g.fill.clamp(0.2, 1.0);
    final ah = height * g.fill.clamp(0.2, 1.0);
    final maxCols = g.maxColumns.clamp(1, 12);
    final cols = g.fixedColumns
        ? math.min(n, maxCols)
        : bestColumns(n, aw, ah, maxCols, gap, aspect);
    final rows = (n / cols).ceil();
    final cw = _cellWidth(cols, rows, aw, ah, gap, aspect);
    final ch = cw / aspect;
    final pitchX = cw * (1 + gap);
    final pitchY = ch + cw * gap;
    final gridH = rows * ch + (rows - 1) * cw * gap;
    final top = (height - gridH) / 2;
    final jitter = g.tiltJitter.clamp(0.0, 20.0);

    final cells = <FlagGridCell>[];
    // The short row (if any) is the last, like wrapping text, or the first,
    // like a ribbon rack; either way it is centred.
    final short = n % cols;
    final lead = g.shortRowFirst && short != 0 ? short : 0;
    for (var i = 0; i < n; i++) {
      final int row, col;
      if (lead > 0) {
        row = i < lead ? 0 : 1 + (i - lead) ~/ cols;
        col = i < lead ? i : (i - lead) % cols;
      } else {
        row = i ~/ cols;
        col = i % cols;
      }
      final int inRow;
      if (lead > 0) {
        inRow = row == 0 ? lead : cols;
      } else {
        inRow = row == rows - 1 ? n - row * cols : cols;
      }
      final rowW = inRow * cw + (inRow - 1) * cw * gap;
      final left = (width - rowW) / 2 + col * pitchX;
      final rng = DeterministicRng(
          DeterministicRng.hashString('flagGrid|$seed|$i|${codes[i]}'));
      final tilt = jitter == 0 ? 0.0 : (rng.nextDouble() * 2 - 1) * jitter;
      cells.add(FlagGridCell(
        index: i,
        code: codes[i],
        row: row,
        column: col,
        left: left,
        top: top + row * pitchY,
        width: cw,
        height: ch,
        rotationDeg: tilt,
      ));
    }
    return FlagGridLayout(
        width: width, height: height, columns: cols, rows: rows, cells: cells);
  }

  /// [recipe]'s grid at its canvas aspect, or null without
  /// [DesignRecipe.flagGrid].
  static FlagGridLayout? ofRecipe(DesignRecipe recipe, {double height = 1000}) {
    final g = recipe.flagGrid;
    if (g == null) return null;
    final aspect = canvasAspectOf(recipe.composition.orientation);
    return compute(g,
        width: height * aspect,
        height: height,
        codes: [for (final f in recipe.content.flags) f.code],
        seed: recipe.seed);
  }
}
