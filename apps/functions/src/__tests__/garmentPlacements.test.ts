// M259 — each garment offers only the print areas Printful has.

import fixture from '../assets/garment_placements.json';
import {
  disallowedFaces,
  facesError,
  Face,
  GARMENT_PLACEMENTS,
  mockupStyleIds,
  RIB_GHOST_STYLE_BACK,
  RIB_GHOST_STYLE_FRONT,
  RIB_PRINT_AREA,
  TANK_GHOST_STYLE_BACK,
  TANK_GHOST_STYLE_FRONT,
  TANK_LABEL_AREA,
  TEE_COLLAGE_STYLE,
} from '../garments';
import { buildMockupPlacements } from '../mockupPlacements';
import { printedSides } from '../mockupCollage';
import { printfulOrderFiles } from '../printfulOrder';

const BOTH = { front: true, back: true };
const FRONT = { front: true, back: false };
const BACK = { front: false, back: true };

describe('GARMENT_PLACEMENTS', () => {
  it('is read from the shared fixture (Printful, 2026-12-09)', () => {
    expect(fixture.garments.tank.printfulProductId).toBe(857);
    expect(GARMENT_PLACEMENTS.tee.faces).toEqual(['front', 'back']);
    expect(GARMENT_PLACEMENTS.tank.faces).toEqual(['front', 'back']);
    expect(GARMENT_PLACEMENTS.rib.faces).toEqual(['front', 'back']);
    expect(GARMENT_PLACEMENTS.tank.areas.back).toEqual({ top: 0, left: 0, width: 10, height: 12 });
    expect(GARMENT_PLACEMENTS.rib.areas.front).toEqual({ top: 0, left: 0, width: 7, height: 8 });
    expect(TANK_LABEL_AREA).toEqual({ top: 0, left: 0, width: 2, height: 0.75 });
    expect(RIB_PRINT_AREA).toEqual({ top: 0, left: 0, width: 7, height: 8 });
  });

  it('the mark label comes from the table', () => {
    expect(GARMENT_PLACEMENTS.tee.label).toBe('label_outside');
    expect(GARMENT_PLACEMENTS.tank.label).toBe('label_inside');
    expect(GARMENT_PLACEMENTS.rib.label).toBe('label_outside');

    const tank = GARMENT_PLACEMENTS.tank;
    const p = buildMockupPlacements('f', null, 'center', true, 'l', {
      placement: tank.label,
      area: tank.labelArea,
    });
    expect(p[1]).toEqual({
      placement: 'label_inside',
      technique: 'dtg',
      layers: [{ type: 'file', url: 'l', position: { top: 0, left: 0, width: 2, height: 0.75 } }],
    });
    expect(printfulOrderFiles('f', null, 'l', tank.label)).toContainEqual({ type: 'label_inside', url: 'l' });
    expect(printfulOrderFiles('f', null, 'l', GARMENT_PLACEMENTS.rib.label)).toContainEqual({
      type: 'label_outside',
      url: 'l',
    });
  });

  it("lays the back over the garment's own back area", () => {
    const tank = GARMENT_PLACEMENTS.tank;
    const p = buildMockupPlacements(null, 'b', 'center', true, null, undefined, tank.areas.front, tank.areas.back);
    expect(p).toEqual([
      {
        placement: 'back',
        technique: 'dtg',
        layers: [{ type: 'file', url: 'b', position: { top: 0, left: 0, width: 10, height: 12 } }],
      },
    ]);
  });
});

describe('a disallowed face is refused', () => {
  const saved = GARMENT_PLACEMENTS.tank.faces;
  afterEach(() => {
    GARMENT_PLACEMENTS.tank.faces = saved;
  });

  it('every garment allows both faces today', () => {
    for (const g of ['tee', 'tank', 'rib'] as const) {
      expect(disallowedFaces(g, BOTH)).toEqual([]);
      expect(facesError(g, BOTH)).toBeNull();
    }
  });

  it('a front-only garment refuses a back, with a clear message', () => {
    GARMENT_PLACEMENTS.tank.faces = ['front'] as Face[];
    expect(disallowedFaces('tank', BOTH)).toEqual(['back']);
    expect(disallowedFaces('tank', FRONT)).toEqual([]);
    expect(facesError('tank', FRONT)).toBeNull();
    expect(facesError('tank', BACK)).toBe(
      "This tank can't print on the back: it prints on the front only. Update the app and choose a layout again.",
    );
  });
});

describe('mockup styles per design faces', () => {
  it('a tank asks only for the faces that print', () => {
    expect(mockupStyleIds('tank', FRONT)).toEqual([TANK_GHOST_STYLE_FRONT]);
    expect(mockupStyleIds('tank', BACK)).toEqual([TANK_GHOST_STYLE_BACK]);
    expect(mockupStyleIds('tank', BOTH)).toEqual([TANK_GHOST_STYLE_FRONT, TANK_GHOST_STYLE_BACK]);
    expect(mockupStyleIds('rib', FRONT)).toEqual([RIB_GHOST_STYLE_FRONT]);
    expect(mockupStyleIds('rib', BOTH)).toEqual([RIB_GHOST_STYLE_FRONT, RIB_GHOST_STYLE_BACK]);
  });

  it('the tee keeps its one-image collage', () => {
    expect(mockupStyleIds('tee', FRONT)).toEqual([TEE_COLLAGE_STYLE]);
    expect(mockupStyleIds('tee', BOTH)).toEqual([TEE_COLLAGE_STYLE]);
  });

  it('the cart never joins a blank side', () => {
    const sides = { front: 'F', back: 'B' };
    expect(printedSides(sides, FRONT)).toEqual({ front: 'F', back: null });
    expect(printedSides(sides, BACK)).toEqual({ front: null, back: 'B' });
    expect(printedSides(sides, BOTH)).toEqual(sides);
    // An older config that doesn't say: unchanged.
    expect(printedSides(sides, { front: false, back: false })).toEqual(sides);
  });
});
