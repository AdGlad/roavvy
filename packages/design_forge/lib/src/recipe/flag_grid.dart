/// Flags in a grid that flows over as many rows as it needs
/// (`DesignRecipe.flagGrid`): the many-country Flag Grid signature (M244).
///
/// Every country in the recipe's `content.flags` gets one equal cell, in
/// list order, in rows of at most [maxColumns]; a short last row is centred,
/// like words wrapping onto a new line. Each flag fits whole inside its cell
/// ([contain]) or fills it ([contain] false, cropped), with rounded
/// corners and an optional hairline [outline] so white-field flags keep an
/// edge on a white shirt. Sizes are fractions of a cell, so preview and
/// print match; any tilt is seeded from the recipe seed.
///
/// With [cellStyle] [ribbonCells] each country is a medal service ribbon
/// instead (M245): its flag's colours as symmetric vertical stripes, with
/// woven fabric and a slight bevel, in a rack of [maxColumns] across
/// ([fixedColumns]) whose short row sits on top, centred ([shortRowFirst]),
/// the way service ribbons are worn.
///
/// Like the other new groups, [toJson] writes every field.
class FlagGrid {
  const FlagGrid({
    this.maxColumns = 5,
    this.fill = 0.92,
    this.gap = 0.14,
    this.cellAspect = 4 / 3,
    this.contain = true,
    this.cornerRadius = 0.06,
    this.outline = 0.012,
    this.tiltJitter = 0,
    this.cellStyle = flagCells,
    this.fixedColumns = false,
    this.shortRowFirst = false,
    this.bevel = 0,
    this.weave = 0,
  });

  /// [cellStyle]: each cell shows the flag itself.
  static const String flagCells = 'flag';

  /// [cellStyle]: each cell is a service ribbon in the flag's colours.
  static const String ribbonCells = 'ribbon';

  static const Set<String> cellStyles = {flagCells, ribbonCells};

  /// Most flags in a row. The grid picks the column count (up to this) that
  /// makes the flags biggest, so a few flags sit in one row and many wrap.
  final int maxColumns;

  /// How much of the canvas the whole grid may use (each side).
  final double fill;

  /// Space between cells, as a fraction of a cell's width.
  final double gap;

  /// Width ÷ height of every cell. 4:3 matches the flag art (flag-icons),
  /// so contain and cover agree; 3:2 or wider letterboxes / crops.
  final double cellAspect;

  /// True: the whole flag fits in its cell, centred (nothing cropped; Nepal's
  /// pennant keeps its shape). False: it covers the cell, cropped.
  final bool contain;

  /// Corner rounding, as a fraction of the flag's shorter side (0 = square).
  final double cornerRadius;

  /// Hairline around each flag, as a fraction of a cell's height (0 = none).
  /// Drawn in a neutral grey that reads on light and dark shirts.
  final double outline;

  /// Each flag turns by up to this many degrees either way (seeded per
  /// flag), for a hand-pinned look; 0 = a neat grid.
  final double tiltJitter;

  /// What each cell shows: [flagCells] or [ribbonCells].
  final String cellStyle;

  /// True: always [maxColumns] across (a ribbon rack), fewer only when there
  /// are fewer countries. False: the grid picks its width.
  final bool fixedColumns;

  /// True: the short row is the top one (ribbon racks); false: the last.
  final bool shortRowFirst;

  /// Fabric shading, 0..1: a light top edge and a darker bottom edge.
  final double bevel;

  /// Woven texture, 0..1: fine vertical threads across each cell.
  final double weave;

  bool get isRibbon => cellStyle == ribbonCells;

  Map<String, Object?> toJson() => {
        'maxColumns': maxColumns,
        'fill': fill,
        'gap': gap,
        'cellAspect': cellAspect,
        'contain': contain,
        'cornerRadius': cornerRadius,
        'outline': outline,
        'tiltJitter': tiltJitter,
        'cellStyle': cellStyle,
        'fixedColumns': fixedColumns,
        'shortRowFirst': shortRowFirst,
        'bevel': bevel,
        'weave': weave,
      };

  factory FlagGrid.fromJson(Map<String, Object?> j) {
    const d = FlagGrid();
    double n(String k, double f) => (j[k] as num?)?.toDouble() ?? f;
    final g = FlagGrid(
      maxColumns: (j['maxColumns'] as num?)?.toInt() ?? d.maxColumns,
      fill: n('fill', d.fill),
      gap: n('gap', d.gap),
      cellAspect: n('cellAspect', d.cellAspect),
      contain: j['contain'] as bool? ?? d.contain,
      cornerRadius: n('cornerRadius', d.cornerRadius),
      outline: n('outline', d.outline),
      tiltJitter: n('tiltJitter', d.tiltJitter),
      cellStyle: j['cellStyle'] as String? ?? d.cellStyle,
      fixedColumns: j['fixedColumns'] as bool? ?? d.fixedColumns,
      shortRowFirst: j['shortRowFirst'] as bool? ?? d.shortRowFirst,
      bevel: n('bevel', d.bevel),
      weave: n('weave', d.weave),
    );
    if (!cellStyles.contains(g.cellStyle)) {
      throw FormatException(
          'flagGrid.cellStyle must be one of $cellStyles, not ${g.cellStyle}');
    }
    if (g.bevel < 0 || g.bevel > 1 || g.weave < 0 || g.weave > 1) {
      throw const FormatException('flagGrid.bevel and weave must be in [0, 1]');
    }
    if (g.maxColumns < 1 || g.maxColumns > 12) {
      throw FormatException(
          'flagGrid.maxColumns must be 1..12, not ${g.maxColumns}');
    }
    if (g.fill <= 0.2 || g.fill > 1) {
      throw FormatException('flagGrid.fill must be in (0.2, 1], not ${g.fill}');
    }
    if (g.gap < 0 || g.gap > 1) {
      throw FormatException('flagGrid.gap must be in [0, 1], not ${g.gap}');
    }
    if (g.cellAspect < 0.5 || g.cellAspect > 6) {
      throw FormatException(
          'flagGrid.cellAspect must be in [0.5, 6], not ${g.cellAspect}');
    }
    if (g.cornerRadius < 0 || g.cornerRadius > 0.5) {
      throw FormatException(
          'flagGrid.cornerRadius must be in [0, 0.5], not ${g.cornerRadius}');
    }
    if (g.outline < 0 || g.outline > 0.1) {
      throw FormatException(
          'flagGrid.outline must be in [0, 0.1], not ${g.outline}');
    }
    return g;
  }

  FlagGrid copyWith({
    int? maxColumns,
    double? fill,
    double? gap,
    double? cellAspect,
    bool? contain,
    double? cornerRadius,
    double? outline,
    double? tiltJitter,
    String? cellStyle,
    bool? fixedColumns,
    bool? shortRowFirst,
    double? bevel,
    double? weave,
  }) =>
      FlagGrid(
        maxColumns: maxColumns ?? this.maxColumns,
        fill: fill ?? this.fill,
        gap: gap ?? this.gap,
        cellAspect: cellAspect ?? this.cellAspect,
        contain: contain ?? this.contain,
        cornerRadius: cornerRadius ?? this.cornerRadius,
        outline: outline ?? this.outline,
        tiltJitter: tiltJitter ?? this.tiltJitter,
        cellStyle: cellStyle ?? this.cellStyle,
        fixedColumns: fixedColumns ?? this.fixedColumns,
        shortRowFirst: shortRowFirst ?? this.shortRowFirst,
        bevel: bevel ?? this.bevel,
        weave: weave ?? this.weave,
      );
}
