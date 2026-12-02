import 'canonical_json.dart';
import 'captions.dart';
import 'design_axis.dart';
import 'brush_stroke.dart';
import 'globe.dart';
import 'split_pair.dart';
import 'recipe_parts.dart';
import 'torn_strips.dart';
import 'heart_pair.dart';
import 'flag_grid.dart';
import 'heart_wall.dart';
import 'watercolour.dart';
import 'versions.dart';

/// The design "family" — the top-level look. Extensible: unknown names decode to
/// [DesignFamily.unknown] so old/new recipes stay forward/backward compatible.
enum DesignFamily {
  singleHero,
  duoBlend,
  grid,
  passportStamp,
  timeline,
  typographic,
  badge,
  wordCloud,
  landmark,
  journeys,
  frontRibbon,
  achievements,
  stats,
  tornHero,

  /// One flag turned to portrait and torn into ragged hanging strips — see
  /// [TornStrips] (recipe type `portrait_torn_flag`).
  portraitTornFlag,

  /// Two flags in one block meeting along a seam — see [SplitPair]
  /// (Curtain Split, Diagonal Split; ADR-185).
  splitPair,
  unknown;

  String get id => this == DesignFamily.unknown ? 'unknown' : name;

  static DesignFamily fromId(String? id) {
    for (final f in DesignFamily.values) {
      if (f.name == id) return f;
    }
    return DesignFamily.unknown;
  }
}

enum Orientation {
  portrait,
  landscape,
  square;

  static Orientation fromId(String? id) {
    for (final v in Orientation.values) {
      if (v.name == id) return v;
    }
    return Orientation.portrait;
  }
}

/// One flag reference with a relative [weight] (weighting is first-class, so a
/// blend can favour one flag). [code] is an ISO-3166-1 alpha-2 lowercase code.
class FlagRef {
  const FlagRef(this.code, {this.weight = 1.0});

  final String code;
  final double weight;

  Map<String, Object?> toJson() => {'code': code, 'weight': weight};

  factory FlagRef.fromJson(Map<String, Object?> json) => FlagRef(
        json['code']! as String,
        weight: (json['weight'] as num?)?.toDouble() ?? 1.0,
      );

  @override
  bool operator ==(Object other) =>
      other is FlagRef && other.code == code && other.weight == weight;

  @override
  int get hashCode => Object.hash(code, weight);
}

/// A data-driven entry for the timeline / journeys / word-cloud families: a
/// country ([code]) with its display [label] (name — the pure engine can't look
/// names up, so the recipe carries it), optional trip dates, and a [weight]
/// (visit frequency → word-cloud sizing). Kept in the recipe so these designs
/// are self-contained and reproducible.
class RecipeEntry {
  const RecipeEntry({
    required this.code,
    this.label = '',
    this.start,
    this.end,
    this.weight = 1,
  });

  final String code;
  final String label;
  final DateTime? start;
  final DateTime? end;
  final int weight;

  Map<String, Object?> toJson() => {
        'code': code,
        if (label.isNotEmpty) 'label': label,
        if (start != null) 'start': start!.toIso8601String(),
        if (end != null) 'end': end!.toIso8601String(),
        if (weight != 1) 'weight': weight,
      };

  factory RecipeEntry.fromJson(Map<String, Object?> j) => RecipeEntry(
        code: j['code']! as String,
        label: (j['label'] as String?) ?? '',
        start: j['start'] == null ? null : DateTime.parse(j['start'] as String),
        end: j['end'] == null ? null : DateTime.parse(j['end'] as String),
        weight: (j['weight'] as num?)?.toInt() ?? 1,
      );
}

/// The concrete travel content drawn.
class RecipeContent {
  const RecipeContent({
    required this.flags,
    this.source,
    this.entries = const [],
    this.meta = const {},
  });

  final List<FlagRef> flags;
  final String? source;

  /// Data-driven entries for timeline / journeys / word-cloud designs. Empty for
  /// flag-only families (grid/hero/…).
  final List<RecipeEntry> entries;

  /// Freeform baked-in values for label/stat designs (badge / achievements /
  /// stats): e.g. `{scope, count, trips, continents, worldPct, milestone}`.
  /// Kept in the recipe so these designs are self-contained + reproducible.
  final Map<String, Object?> meta;

  Map<String, Object?> toJson() => {
        'flags': [for (final f in flags) f.toJson()],
        if (source != null) 'source': source,
        if (entries.isNotEmpty)
          'entries': [for (final e in entries) e.toJson()],
        if (meta.isNotEmpty) 'meta': meta,
      };

  factory RecipeContent.fromJson(Map<String, Object?> json) => RecipeContent(
        flags: [
          for (final f in (json['flags'] as List? ?? const []))
            FlagRef.fromJson((f as Map).cast<String, Object?>()),
        ],
        source: json['source'] as String?,
        entries: [
          for (final e in (json['entries'] as List? ?? const []))
            RecipeEntry.fromJson((e as Map).cast<String, Object?>()),
        ],
        meta: (json['meta'] as Map?)?.cast<String, Object?>() ?? const {},
      );
}

/// Overall artwork footprint on the garment (was the mobile `ImageSize`). The
/// [scale] getter maps to a fraction of the print area the artwork fills.
enum SizeClass {
  small,
  medium,
  large;

  /// Artwork footprint as a fraction of the frame's limiting dimension.
  double get scale => switch (this) {
        SizeClass.small => 0.75,
        SizeClass.medium => 0.9,
        SizeClass.large => 1.0,
      };

  static SizeClass fromId(String? id) {
    for (final v in SizeClass.values) {
      if (v.name == id) return v;
    }
    return SizeClass.medium;
  }
}

/// One band of a layered outline ([Composition.outlineRings]).
class OutlineRing {
  const OutlineRing({required this.width, this.colour = Composition.autoOutline});

  /// Band width, % of the canvas short side.
  final double width;

  /// `#RRGGBB`, `auto` (dark on light garments, light on dark) or [gap]
  /// (a transparent band — space between the artwork and the next ring).
  final String colour;

  /// [colour] value for a transparent spacer band.
  static const String gap = 'none';

  Map<String, Object?> toJson() => {'width': width, 'colour': colour};

  factory OutlineRing.fromJson(Map<String, Object?> j) {
    final width = (j['width'] as num?)?.toDouble() ?? 0;
    final colour = j['colour'] as String? ?? Composition.autoOutline;
    if (width < 0 || width > 5) {
      throw FormatException('outline ring width must be 0–5, not $width');
    }
    if (colour != Composition.autoOutline &&
        colour != OutlineRing.gap &&
        !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(colour)) {
      throw FormatException('outline ring colour must be auto, none or #RRGGBB, not $colour');
    }
    return OutlineRing(width: width, colour: colour);
  }
}

/// The macro layout skeleton.
class Composition {
  const Composition({
    required this.family,
    this.orientation = Orientation.portrait,
    this.layoutMode,
    this.fillAlgorithm,
    this.rowCount,
    this.density = Density.balanced,
    this.jitter = 0.0,
    this.placement,
    this.copiesPerCountry = 1,
    this.statementHero = false,
    this.sizeClass = SizeClass.medium,
    this.rotation = 0,
    this.outlineWidth = 0,
    this.outlineColour = autoOutline,
    this.outlineRings = const [],
  }) : assert(rotation == 0 || rotation == 90 || rotation == 180 || rotation == 270);

  /// [outlineColour] value that picks dark or light from the garment.
  static const String autoOutline = 'auto';

  /// Quarter turns the finished artwork may be rotated by.
  static const List<int> rotations = [0, 90, 180, 270];

  final DesignFamily family;
  final Orientation orientation;

  /// Degrees ANTICLOCKWISE the finished artwork is turned, applied after every
  /// stage (so text turns with it). One of [rotations]. Omitted from JSON when
  /// 0, so existing recipeIds are unchanged.
  ///
  /// A quarter turn (90/270) also swaps the canvas: the design is drawn on its
  /// own [orientation] and the output takes [canvasOrientation], so a turned
  /// portrait design fills a landscape canvas edge to edge.
  final int rotation;

  /// Width of a keyline drawn around the artwork's OUTER edge (and the gaps
  /// between torn strips), as a percentage of the canvas short side; 0 = none.
  /// Holes inside the artwork (distress) are not outlined. Applied after every
  /// stage, before [rotation]. Omitted from JSON when 0.
  final double outlineWidth;

  /// Keyline colour: [autoOutline] (dark on a light garment, light on a dark
  /// one) or `#RRGGBB`. Omitted from JSON when auto.
  final String outlineColour;

  /// Layered keylines around the outer edge, innermost first — e.g. a thin
  /// dark line, a cream band and a dark outer line for varsity lettering.
  /// When non-empty it replaces [outlineWidth]/[outlineColour]. Omitted from
  /// JSON when empty.
  final List<OutlineRing> outlineRings;

  /// True for 90° and 270°.
  bool get isQuarterTurn => rotation == 90 || rotation == 270;

  /// The shape of the RENDERED artwork: [orientation], swapped by a quarter
  /// turn. Everything that sizes a canvas or a print area uses this.
  Orientation get canvasOrientation => !isQuarterTurn
      ? orientation
      : switch (orientation) {
          Orientation.portrait => Orientation.landscape,
          Orientation.landscape => Orientation.portrait,
          Orientation.square => Orientation.square,
        };

  /// Grid-family layout mode (null for non-grid families).
  final LayoutMode? layoutMode;

  /// How multiple flag instances pack the frame (grid template). Null = grid.
  final FillAlgorithm? fillAlgorithm;
  final int? rowCount;
  final Density density;
  final double jitter;
  final Placement? placement;

  /// How many times each country's flag is repeated into the layout (was the
  /// mobile `flagRepeatCount`). 1 = one instance per country.
  final int copiesPerCountry;

  /// Typographic path: lead with the traveller's COUNT as a bold hero (was the
  /// mobile `statementHero`) instead of a list of names.
  final bool statementHero;

  /// Overall artwork footprint (was the mobile `ImageSize`).
  final SizeClass sizeClass;

  Map<String, Object?> toJson() => {
        'family': family.id,
        'orientation': orientation.name,
        if (layoutMode != null) 'layoutMode': layoutMode!.name,
        if (fillAlgorithm != null) 'fillAlgorithm': fillAlgorithm!.name,
        if (rowCount != null) 'rowCount': rowCount,
        if (density != Density.balanced) 'density': density.name,
        if (jitter != 0.0) 'jitter': jitter,
        if (placement != null) 'placement': placement!.toJson(),
        if (copiesPerCountry != 1) 'copiesPerCountry': copiesPerCountry,
        if (statementHero) 'statementHero': statementHero,
        if (sizeClass != SizeClass.medium) 'sizeClass': sizeClass.name,
        if (rotation != 0) 'rotation': rotation,
        if (outlineWidth != 0) 'outlineWidth': outlineWidth,
        if (outlineColour != autoOutline) 'outlineColour': outlineColour,
        if (outlineRings.isNotEmpty)
          'outlineRings': [for (final r in outlineRings) r.toJson()],
      };

  factory Composition.fromJson(Map<String, Object?> json) {
    final rotation = (json['rotation'] as num?)?.toInt() ?? 0;
    if (!rotations.contains(rotation)) {
      throw FormatException('rotation must be one of $rotations, not $rotation');
    }
    final outlineWidth = (json['outlineWidth'] as num?)?.toDouble() ?? 0;
    if (outlineWidth < 0 || outlineWidth > 5) {
      throw FormatException('outlineWidth must be 0–5 (% of the short side), not $outlineWidth');
    }
    final outlineColour = json['outlineColour'] as String? ?? autoOutline;
    if (outlineColour != autoOutline &&
        !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(outlineColour)) {
      throw FormatException('outlineColour must be "auto" or #RRGGBB, not $outlineColour');
    }
    final rings = [
      for (final r in (json['outlineRings'] as List? ?? const []))
        OutlineRing.fromJson((r as Map).cast<String, Object?>()),
    ];
    return Composition._fromJson(json, rotation).copyWith(
        outlineWidth: outlineWidth,
        outlineColour: outlineColour,
        outlineRings: rings);
  }

  factory Composition._fromJson(Map<String, Object?> json, int rotation) =>
      Composition(
        rotation: rotation,
        family: DesignFamily.fromId(json['family'] as String?),
        orientation: Orientation.fromId(json['orientation'] as String?),
        layoutMode: json['layoutMode'] == null
            ? null
            : LayoutMode.fromId(json['layoutMode'] as String?),
        fillAlgorithm: json['fillAlgorithm'] == null
            ? null
            : FillAlgorithm.fromId(json['fillAlgorithm'] as String?),
        rowCount: (json['rowCount'] as num?)?.toInt(),
        density: Density.fromId(json['density'] as String?),
        jitter: (json['jitter'] as num?)?.toDouble() ?? 0.0,
        placement: json['placement'] == null
            ? null
            : Placement.fromJson(
                (json['placement'] as Map).cast<String, Object?>()),
        copiesPerCountry: (json['copiesPerCountry'] as num?)?.toInt() ?? 1,
        statementHero: (json['statementHero'] as bool?) ?? false,
        sizeClass: SizeClass.fromId(json['sizeClass'] as String?),
      );

  Composition copyWith({
    DesignFamily? family,
    Orientation? orientation,
    LayoutMode? layoutMode,
    FillAlgorithm? fillAlgorithm,
    int? rowCount,
    Density? density,
    double? jitter,
    Placement? placement,
    int? copiesPerCountry,
    bool? statementHero,
    SizeClass? sizeClass,
    int? rotation,
    double? outlineWidth,
    String? outlineColour,
    List<OutlineRing>? outlineRings,
  }) =>
      Composition(
        outlineRings: outlineRings ?? this.outlineRings,
        rotation: rotation ?? this.rotation,
        outlineWidth: outlineWidth ?? this.outlineWidth,
        outlineColour: outlineColour ?? this.outlineColour,
        family: family ?? this.family,
        orientation: orientation ?? this.orientation,
        layoutMode: layoutMode ?? this.layoutMode,
        fillAlgorithm: fillAlgorithm ?? this.fillAlgorithm,
        rowCount: rowCount ?? this.rowCount,
        density: density ?? this.density,
        jitter: jitter ?? this.jitter,
        placement: placement ?? this.placement,
        copiesPerCountry: copiesPerCountry ?? this.copiesPerCountry,
        statementHero: statementHero ?? this.statementHero,
        sizeClass: sizeClass ?? this.sizeClass,
      );
}

/// How a recipe came to exist. Never part of the content hash and never feeds
/// the seed — pure bookkeeping for studio batches / telemetry / regression.
class RecipeProvenance {
  const RecipeProvenance({
    this.generator,
    this.parentRecipeIds = const [],
    this.batchId,
    this.createdAtEpochMs,
  });

  final String? generator;
  final List<String> parentRecipeIds;
  final String? batchId;
  final int? createdAtEpochMs;

  Map<String, Object?> toJson() => {
        if (generator != null) 'generator': generator,
        if (parentRecipeIds.isNotEmpty) 'parentRecipeIds': parentRecipeIds,
        if (batchId != null) 'batchId': batchId,
        if (createdAtEpochMs != null) 'createdAtEpochMs': createdAtEpochMs,
      };

  factory RecipeProvenance.fromJson(Map<String, Object?> json) =>
      RecipeProvenance(
        generator: json['generator'] as String?,
        parentRecipeIds: [
          for (final id in (json['parentRecipeIds'] as List? ?? const []))
            id as String,
        ],
        batchId: json['batchId'] as String?,
        createdAtEpochMs: (json['createdAtEpochMs'] as num?)?.toInt(),
      );
}

/// A deterministic, PARAMETRIC description of one T-shirt design — a reproducible
/// recipe (rules + parameters + [seed]), never a stored raster.
///
/// Given the same `(schemaVersion, engineVersion, grammarVersion, assetsVersion,
/// seed, content, composition)` the renderer must produce visually-equivalent
/// output. [recipeId] is a stable content hash over exactly those fields
/// ([provenance] is excluded), so two recipes that render identically share an
/// id — caches, telemetry, and regression goldens all key off it.
///
/// This is the Phase-0 minimal core (identity + content + composition). New
/// dimensions (clip, edge treatment, colour, effects, typography, motifs) are
/// added as append-only optional fields so old recipes keep their meaning.
class DesignRecipe {
  const DesignRecipe({
    required this.seed,
    required this.content,
    required this.composition,
    this.flagCombination,
    this.clip,
    this.edgeTreatment,
    this.palette,
    this.effects,
    this.typography,
    this.tornStrips,
    this.watercolour,
    this.globe,
    this.brushStroke,
    this.heartPair,
    this.heartWall,
    this.flagGrid,
    this.captions,
    this.splitPair,
    this.motifs = const [],
    this.axisSeeds = const {},
    this.schemaVersion = kSchemaVersion,
    this.engineVersion = kEngineVersion,
    this.grammarVersion = kGrammarVersion,
    this.assetsVersion = kAssetsVersion,
    this.provenance,
  });

  final int schemaVersion;
  final String engineVersion;
  final String grammarVersion;
  final String assetsVersion;

  /// The deterministic driver. Every stochastic grammar choice derives from a
  /// named sub-stream of this seed. Persisted so print == preview.
  final int seed;

  final RecipeContent content;
  final Composition composition;

  // Optional, append-only dimension groups. Absent groups don't affect the hash.
  final FlagCombination? flagCombination;
  final Clip? clip;
  final EdgeTreatment? edgeTreatment;
  final Palette? palette;
  final Effects? effects;
  final Typography? typography;

  /// Parameters of the `portrait_torn_flag` recipe; read only when the family
  /// is [DesignFamily.portraitTornFlag].
  final TornStrips? tornStrips;

  /// Watercolour painting of the clipped artwork; null = none.
  final Watercolour? watercolour;

  /// The flag wrapped onto a ball; null = none.
  final Globe? globe;

  /// The flag painted as one dry-brush stroke (Brush Flag); null = none.
  final BrushStroke? brushStroke;

  /// Two flags in brushed hearts (Shared Heart / Twin Hearts); null = none.
  final HeartPair? heartPair;

  /// Many flags in a grid of brushed hearts (Heart Wall); null = none.
  final HeartWall? heartWall;

  /// Many flags in a grid that wraps onto new rows (Flag Grid); null = none.
  final FlagGrid? flagGrid;

  /// Text above / below the artwork; null = none.
  final Captions? captions;

  /// Two flags split along a seam; read when the family is
  /// [DesignFamily.splitPair]. Null = none.
  final SplitPair? splitPair;
  final List<Motif> motifs;

  /// Per-axis re-roll seeds, keyed by [DesignAxis.key]. Empty by default: an
  /// untouched recipe derives every axis from the master [seed] and therefore
  /// reproduces its original output exactly. Setting one axis's seed re-rolls
  /// only that axis (see `LabShowcaseGenerator.reroll`). Included in the content
  /// hash and JSON so a re-rolled recipe has a distinct, reproducible id.
  final Map<String, int> axisSeeds;

  final RecipeProvenance? provenance;

  /// The effective seed for [axis]: its per-axis override if set, else [seed].
  int seedForAxis(DesignAxis axis) => axisSeeds[axis.key] ?? seed;

  /// The fields that define the artwork — everything the hash covers.
  Map<String, Object?> _hashableJson() => {
        'schemaVersion': schemaVersion,
        'engineVersion': engineVersion,
        'grammarVersion': grammarVersion,
        'assetsVersion': assetsVersion,
        'seed': seed,
        'content': content.toJson(),
        'composition': composition.toJson(),
        if (flagCombination != null) 'flagCombination': flagCombination!.toJson(),
        if (clip != null) 'clip': clip!.toJson(),
        if (edgeTreatment != null) 'edgeTreatment': edgeTreatment!.toJson(),
        if (palette != null) 'palette': palette!.toJson(),
        if (effects != null) 'effects': effects!.toJson(),
        if (typography != null) 'typography': typography!.toJson(),
        if (tornStrips != null) 'tornStrips': tornStrips!.toJson(),
        if (watercolour != null) 'watercolour': watercolour!.toJson(),
        if (globe != null) 'globe': globe!.toJson(),
        if (brushStroke != null) 'brushStroke': brushStroke!.toJson(),
        if (heartPair != null) 'heartPair': heartPair!.toJson(),
        if (heartWall != null) 'heartWall': heartWall!.toJson(),
        if (flagGrid != null) 'flagGrid': flagGrid!.toJson(),
        if (captions != null) 'captions': captions!.toJson(),
        if (splitPair != null) 'splitPair': splitPair!.toJson(),
        if (motifs.isNotEmpty)
          'motifs': [for (final m in motifs) m.toJson()],
        // Omitted when empty so pre-M2 recipes keep their exact recipeId; keys
        // are canonically sorted by the encoder.
        if (axisSeeds.isNotEmpty) 'axisSeeds': {...axisSeeds},
      };

  /// Stable content hash of the design (excludes [provenance] and [recipeId]).
  String get recipeId => stableContentHash(canonicalJsonEncode(_hashableJson()));

  /// True when this design's ink is ADAPTIVE — re-inkable for contrast against
  /// the garment — rather than a flag fill with its own semantic colours.
  ///
  /// Classified from the recipe alone, because the renderer's colour stage only
  /// ever sees flattened pixels: a typographic family or a `text` clip is
  /// letterforms, a passport stamp whose ink is not `flag` is solid ink, and
  /// [Palette.contrastInk] is the explicit opt-in for line-art and silhouette
  /// designs the structural test cannot detect. Flag-filled shapes are NOT
  /// adaptive — recolouring them would destroy the thing they mean.
  ///
  /// This is the single source of truth for the rule. `ColourStage` consults it
  /// to decide whether [ColourStrategy.garmentAware] does anything, and the
  /// Studio consults it to decide whether to OFFER that treatment at all — a
  /// "Match shirt" chip on a flag design is a control that changes the recipe
  /// and nothing a wearer could see.
  bool get inkIsAdaptive {
    if (palette?.contrastInk ?? false) return true;
    if (composition.family == DesignFamily.typographic) return true;
    final c = clip;
    if (c != null) {
      if (c.shapeId == 'text') return true;
      // null / 'flag' = filled with the flag (semantic); anything else is ink.
      if (c.ink != null && c.ink != 'flag') return true;
    }
    return false;
  }


  Map<String, Object?> toJson() => {
        ..._hashableJson(),
        'recipeId': recipeId,
        if (provenance != null) 'provenance': provenance!.toJson(),
      };

  factory DesignRecipe.fromJson(Map<String, Object?> json) => DesignRecipe(
        schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? kSchemaVersion,
        engineVersion: json['engineVersion'] as String? ?? kEngineVersion,
        grammarVersion: json['grammarVersion'] as String? ?? kGrammarVersion,
        assetsVersion: json['assetsVersion'] as String? ?? kAssetsVersion,
        seed: (json['seed'] as num).toInt(),
        content:
            RecipeContent.fromJson((json['content'] as Map).cast<String, Object?>()),
        composition: Composition.fromJson(
            (json['composition'] as Map).cast<String, Object?>()),
        flagCombination: _obj(json['flagCombination'], FlagCombination.fromJson),
        clip: _obj(json['clip'], Clip.fromJson),
        edgeTreatment: _obj(json['edgeTreatment'], EdgeTreatment.fromJson),
        palette: _obj(json['palette'], Palette.fromJson),
        effects: _obj(json['effects'], Effects.fromJson),
        typography: _obj(json['typography'], Typography.fromJson),
        tornStrips: _obj(json['tornStrips'], TornStrips.fromJson),
        watercolour: _obj(json['watercolour'], Watercolour.fromJson),
        globe: _obj(json['globe'], Globe.fromJson),
        brushStroke: _obj(json['brushStroke'], BrushStroke.fromJson),
        heartPair: _obj(json['heartPair'], HeartPair.fromJson),
        heartWall: _obj(json['heartWall'], HeartWall.fromJson),
        flagGrid: _obj(json['flagGrid'], FlagGrid.fromJson),
        captions: _obj(json['captions'], Captions.fromJson),
        splitPair: _obj(json['splitPair'], SplitPair.fromJson),
        motifs: [
          for (final m in (json['motifs'] as List? ?? const []))
            Motif.fromJson((m as Map).cast<String, Object?>()),
        ],
        axisSeeds: {
          for (final e in ((json['axisSeeds'] as Map?) ?? const {}).entries)
            e.key.toString(): (e.value as num).toInt(),
        },
        provenance: _obj(json['provenance'], RecipeProvenance.fromJson),
      );

  DesignRecipe copyWith({
    int? seed,
    RecipeContent? content,
    Composition? composition,
    FlagCombination? flagCombination,
    Clip? clip,
    EdgeTreatment? edgeTreatment,
    Palette? palette,
    Effects? effects,
    Typography? typography,
    TornStrips? tornStrips,
    Watercolour? watercolour,
    Globe? globe,
    BrushStroke? brushStroke,
    HeartPair? heartPair,
    HeartWall? heartWall,
    FlagGrid? flagGrid,
    Captions? captions,
    SplitPair? splitPair,
    List<Motif>? motifs,
    Map<String, int>? axisSeeds,
    RecipeProvenance? provenance,
  }) =>
      DesignRecipe(
        seed: seed ?? this.seed,
        content: content ?? this.content,
        composition: composition ?? this.composition,
        flagCombination: flagCombination ?? this.flagCombination,
        clip: clip ?? this.clip,
        edgeTreatment: edgeTreatment ?? this.edgeTreatment,
        palette: palette ?? this.palette,
        effects: effects ?? this.effects,
        typography: typography ?? this.typography,
        tornStrips: tornStrips ?? this.tornStrips,
        watercolour: watercolour ?? this.watercolour,
        globe: globe ?? this.globe,
        brushStroke: brushStroke ?? this.brushStroke,
        heartPair: heartPair ?? this.heartPair,
        heartWall: heartWall ?? this.heartWall,
        flagGrid: flagGrid ?? this.flagGrid,
        captions: captions ?? this.captions,
        splitPair: splitPair ?? this.splitPair,
        motifs: motifs ?? this.motifs,
        axisSeeds: axisSeeds ?? this.axisSeeds,
        schemaVersion: schemaVersion,
        engineVersion: engineVersion,
        grammarVersion: grammarVersion,
        assetsVersion: assetsVersion,
        provenance: provenance ?? this.provenance,
      );
}

/// Decode an optional nested object with [fromJson] if present, else null.
T? _obj<T>(Object? value, T Function(Map<String, Object?>) fromJson) =>
    value == null ? null : fromJson((value as Map).cast<String, Object?>());
