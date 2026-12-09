/// Design Forge — Flutter/dart:ui rendering layer.
///
/// A headless, composable `ui.Canvas` pipeline that turns a `DesignRecipe`
/// (from `design_forge`) into a `ui.Image` + PNG bytes with NO widget tree.
library design_forge_render;

export 'src/asset_resolver.dart';
export 'src/clip/passport_layout.dart';
export 'src/clip/shape_geometry.dart';
export 'src/clip/text_mask.dart';
export 'src/contact_sheet.dart';
export 'src/effects/keyline.dart';
export 'src/fonts/brush_font.dart';
export 'src/fonts/handwritten_font.dart';
export 'src/fonts/varsity_font.dart';
export 'src/effects/textures.dart';
export 'src/geometry/brush_edge.dart';
export 'src/geometry/globe_raster.dart';
export 'src/geometry/torn_mask.dart';
export 'src/geometry/torn_strips_raster.dart';
export 'src/geometry/watercolour_raster.dart';
export 'src/geometry/wear_raster.dart';
export 'src/qa/pair_qa.dart';
export 'src/qa/signature_qa.dart';
export 'src/render_target.dart';
export 'src/renderer.dart';
export 'src/stages/brush_flag_stage.dart';
export 'src/stages/heart_pair_stage.dart';
export 'src/stages/flag_grid_stage.dart';
export 'src/stages/heart_wall_stage.dart';
export 'src/stages/captions_painter.dart';
export 'src/stages/clip_stage.dart';
export 'src/stages/colour_stage.dart';
export 'src/stages/composition_stage.dart';
export 'src/stages/data_layouts.dart';
export 'src/stages/edge_treatment_stage.dart';
export 'src/stages/effects_stage.dart';
export 'src/stages/globe_stage.dart';
export 'src/stages/render_stage.dart';
export 'src/stages/torn_flag_layout.dart';
export 'src/stages/watercolour_stage.dart';
export 'src/svg_flag_resolver.dart';
