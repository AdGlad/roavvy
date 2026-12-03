/// Design Forge — standalone procedural design engine (pure Dart core).
///
/// No `dart:ui`: this library holds the deterministic [DesignRecipe] model, the
/// reproducibility backbone ([DeterministicRng]), and the [RecipeGenerator]
/// contract. Rendering (which needs `dart:ui`) lives in `design_forge_render`.
library design_forge;

export 'src/determinism/deterministic_rng.dart';
export 'src/generation/recipe_generator.dart';
export 'src/geo/country_names.dart';
export 'src/geo/flag_focus.dart';
export 'src/geo/iso3.dart';
export 'src/recipe/brush_stroke.dart';
export 'src/recipe/canonical_json.dart';
export 'src/recipe/captions.dart';
export 'src/recipe/design_axis.dart';
export 'src/recipe/design_recipe.dart';
export 'src/recipe/garment_design.dart';
export 'src/recipe/globe.dart';
export 'src/recipe/heart_pair.dart';
export 'src/recipe/flag_grid.dart';
export 'src/recipe/heart_wall.dart';
export 'src/recipe/split_pair.dart';
export 'src/recipe/procedural_recipe_codec.dart';
export 'src/recipe/recipe_parts.dart';
export 'src/recipe/shape_catalog.dart';
export 'src/recipe/torn_strips.dart';
export 'src/recipe/versions.dart';
export 'src/recipe/watercolour.dart';
export 'src/library/design_library.dart';

// Signature Recipes (ADR-181).
export 'src/signature/heart_pair_layout.dart';
export 'src/signature/flag_grid_layout.dart';
export 'src/signature/ribbon_stripes.dart';
export 'src/signature/heart_wall_layout.dart';
export 'src/signature/pair_geometry.dart';
export 'src/signature/recipe_path.dart';
export 'src/signature/signature_pack_codec.dart';
export 'src/signature/signature_recipe.dart';
export 'src/signature/signature_resolver.dart';
export 'src/signature/variation_envelope.dart';
export 'src/travel/trip.dart';

// Recommendation / preference system.
export 'src/recommendation/design_preferences.dart';
export 'src/recommendation/preference_learner.dart';
export 'src/recommendation/diversity_selector.dart';
export 'src/recommendation/preference_scorer.dart';
export 'src/recommendation/shape_preference.dart';
export 'src/recommendation/stratified_sampler.dart';
export 'src/recommendation/style_cluster.dart';
export 'src/recommendation/variation_generator.dart';
