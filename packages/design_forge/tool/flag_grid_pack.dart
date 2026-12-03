// Writes the Flag Grid (M244) and Service Ribbons (M245) draft packs from code, in canonical form, with
// fresh locks. Run from packages/design_forge:
//
//   dart run tool/flag_grid_pack.dart ../design_studio/assets/signature
//
// Re-running resets the pack to these values (keeping nothing from the
// existing file) and locks its heroes at the sample lists (3, 6, 12, 24, 48
// countries). Tune in the Lab afterwards; the Lab keeps its own edits.
import 'dart:io';

import 'package:design_forge/design_forge.dart';

const flagGrid = FlagGrid(
  maxColumns: 8,
  fill: 0.92,
  gap: 0.14,
  cellAspect: 4 / 3,
  contain: true,
  cornerRadius: 0.06,
  outline: 0.012,
  tiltJitter: 0,
);

/// A rack of medal service ribbons, one per country (M245): three across,
/// short row on top, woven and bevelled. Made for the chest.
const serviceRibbons = FlagGrid(
  maxColumns: 3,
  fill: 0.96,
  gap: 0.025,
  cellAspect: 3.6,
  contain: false,
  cornerRadius: 0.04,
  outline: 0.03,
  tiltJitter: 0,
  cellStyle: FlagGrid.ribbonCells,
  fixedColumns: true,
  shortRowFirst: true,
  bevel: 0.55,
  weave: 0.45,
);

SignatureRecipe serviceRibbonsPack() => SignatureRecipe(
      id: 'service_ribbons',
      title: 'Service Ribbons',
      version: 1,
      status: SignatureStatus.draft,
      countries: SignatureRecipe.anyCount,
      minCountries: 1,
      notes: 'A medal ribbon rack: each country a ribbon in its flag\'s '
          'colours (symmetric vertical stripes), three across, the short row '
          'on top, in the order given (M245); one country is one ribbon. '
          'Defaults to the left chest and is the default chest design of '
          'every tee (M246); any zone works.',
      base: (DesignRecipe(
        seed: 1,
        content: const RecipeContent(flags: []),
        composition: const Composition(
          family: DesignFamily.singleHero,
          orientation: Orientation.portrait,
          sizeClass: SizeClass.large,
        ),
        flagGrid: serviceRibbons,
      ).toJson()
        ..remove('recipeId'))
        ..['content'] = {'flags': SignatureRecipe.countriesToken},
      envelope: VariationEnvelope.fromJson(const {
        'seed': {'min': 1, 'max': 1000000, 'integer': true},
        'flagGrid.maxColumns': {'min': 3, 'max': 4, 'integer': true},
        'flagGrid.bevel': {'min': 0.3, 'max': 0.8},
        'flagGrid.weave': {'min': 0.2, 'max': 0.6},
      }),
      layout: const {
        'front': {'zone': 'leftChest', 'scale': 1},
      },
    );

SignatureRecipe flagGridPack() => SignatureRecipe(
      id: 'flag_grid',
      title: 'Flag Grid',
      version: 1,
      status: SignatureStatus.draft,
      countries: SignatureRecipe.anyCount,
      minCountries: 2,
      notes: 'Every country\'s flag, the same size, in the order given, in '
          'rows that wrap onto new lines like text; a short last row is '
          'centred (M244).',
      base: (DesignRecipe(
        seed: 1,
        content: const RecipeContent(flags: []),
        composition: const Composition(
          family: DesignFamily.singleHero,
          orientation: Orientation.portrait,
          sizeClass: SizeClass.large,
        ),
        flagGrid: flagGrid,
      ).toJson()
        ..remove('recipeId'))
        ..['content'] = {'flags': SignatureRecipe.countriesToken},
      envelope: VariationEnvelope.fromJson(const {
        'seed': {'min': 1, 'max': 1000000, 'integer': true},
        'flagGrid.tiltJitter': {'min': 0, 'max': 4},
        'flagGrid.cornerRadius': {'min': 0, 'max': 0.14},
        'flagGrid.gap': {'min': 0.1, 'max': 0.22},
      }),
    );

void main(List<String> args) {
  final dir = args.isEmpty ? '../design_studio/assets/signature' : args.first;
  for (final raw in [flagGridPack(), serviceRibbonsPack()]) {
    final p = raw.copyWith(locks: {
      for (final l in SignatureList.samples)
        l.key: SignatureResolver.heroFor(raw, l.key).recipeId,
    });
    File('$dir/${p.id}.pack.json')
        .writeAsStringSync(SignaturePackCodec.encode(p));
    // ignore: avoid_print
    print('wrote $dir/${p.id}.pack.json');
  }
}
