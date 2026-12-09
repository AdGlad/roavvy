// Builds the placements of a Printful v2 mockup task (ADR-089, M157).
//
// Gildan 64000 DTG front/back print area: 12"x16" at 150 DPI. LayerPosition
// coordinates are inches within that area.

const PRINT_AREA_W_IN = 12.0;
const PRINT_AREA_H_IN = 16.0;

export type V2LayerPosition = { top: number; left: number; width: number; height: number };

/**
 * Returns the v2 LayerPosition (inches) for the given front placement, within
 * the 12"×16" Gildan 64000 DTG front print area.
 *
 * Industry standard left/right chest logo placement:
 *   - 3.0" below top of print area (neckline ~= top of print area)
 *   - Logo center 4" from shirt center (6" mid-point of 12" canvas)
 *   - Logo size 3.5"×3.5"
 *
 * left_chest  (wearer's left = viewer's right): top=3.0, left=8.25 (center at 10")
 * right_chest (wearer's right = viewer's left): top=3.0, left=0.25 (center at 2")
 * center ('front'): top=3.0, left=4.25 (center at 6") — a centred chest logo, NOT
 *   the full print area. Auto-centring here stretched the ribbon (or duplicated
 *   the back design) across the whole front → "double backside" mockups.
 */
export function frontLayerPosition(frontPosition: string): V2LayerPosition | undefined {
  if (frontPosition === 'left_chest' || frontPosition === 'front_left') {
    // Wearer's left (viewer's right): logo center at 10" from canvas left, 3" from top.
    return { top: 3.0, left: 8.25, width: 3.5, height: 3.5 };
  }
  if (frontPosition === 'right_chest' || frontPosition === 'front_right') {
    // Wearer's right (viewer's left): logo center at 2" from canvas left, 3" from top.
    return { top: 3.0, left: 0.25, width: 3.5, height: 3.5 };
  }
  // center: chest-sized ribbon centred on the 12" width (mid-point 6").
  return { top: 3.0, left: 4.25, width: 3.5, height: 3.5 };
}

/** The whole 12"x16" print area: a print file laid here prints as it looks. */
export const FULL_PRINT_AREA: V2LayerPosition = {
  top: 0,
  left: 0,
  width: PRINT_AREA_W_IN,
  height: PRINT_AREA_H_IN,
};

export type V2Layer = { type: string; url: string; position?: V2LayerPosition };
export type V2Placement = { placement: string; technique: string; layers: V2Layer[] };

/**
 * Front and back layers for the mockup.
 *
 * [frontIsFullPrintArea]: the front URL is a full-area print file whose
 * chest/centre placement is already in its pixels (Studio V2 / Signature
 * tees). It is laid over the whole print area, exactly as it will print.
 * Otherwise it is the legacy cropped mockup copy, positioned by
 * [frontPosition].
 */
/**
 * Printful's outside back-neck label print area (`label_outside`): 3"×3".
 * The Roavvy mark's label file (M234) is exactly this size.
 */
export const LABEL_OUTSIDE_AREA: V2LayerPosition = { top: 0, left: 0, width: 3, height: 3 };

/**
 * [labelOutsideUrl]: the Roavvy mark as Printful's outside back-neck label
 * (M234), for a tee with no back print. Never added beside a back print —
 * Printful refuses `label_outside` with `back`, and a printed back already
 * carries the mark in its own file.
 */
export function buildMockupPlacements(
  frontUrl: string | null,
  backUrl: string | null,
  frontPosition: string,
  frontIsFullPrintArea: boolean,
  labelOutsideUrl: string | null = null,
  // M252: the tank has no outside label; its mark is the inside label.
  label: { placement: string; area: V2LayerPosition } = {
    placement: 'label_outside',
    area: LABEL_OUTSIDE_AREA,
  },
  // M253: a garment's whole front print area (the micro-rib tank's is 7"x8").
  fullArea: V2LayerPosition = FULL_PRINT_AREA,
  // M259: the garment's whole back print area (the racerback's is 10"x12").
  // The back file is always a full-area file, so it is laid over it exactly.
  backArea: V2LayerPosition = FULL_PRINT_AREA,
): V2Placement[] {
  const placements: V2Placement[] = [];
  if (frontUrl) {
    const position = frontIsFullPrintArea ? fullArea : frontLayerPosition(frontPosition);
    const layer: V2Layer = position
      ? { type: 'file', url: frontUrl, position }
      : { type: 'file', url: frontUrl };
    placements.push({ placement: 'front', technique: 'dtg', layers: [layer] });
  }
  if (backUrl) {
    placements.push({
      placement: 'back',
      technique: 'dtg',
      layers: [{ type: 'file', url: backUrl, position: backArea }],
    });
  } else if (labelOutsideUrl) {
    placements.push({
      placement: label.placement,
      technique: 'dtg',
      layers: [{ type: 'file', url: labelOutsideUrl, position: label.area }],
    });
  }
  return placements;
}
