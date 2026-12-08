// M252 — the women's tank: a second garment keyed by a stable id.

import { canonicalVariantGid, priceVariantGids, storeVariantGid } from '../catalogue';
import {
  RIB_COLOURS,
  RIB_PRINTFUL_VARIANT_IDS,
  RIB_SIZES,
  RIB_STORE_GIDS,
  ribKey,
  TANK_COLOURS,
  TANK_PRINTFUL_VARIANT_IDS,
  TANK_SIZES,
  TANK_STORE_GIDS,
  garmentOf,
  tankKey,
} from '../garments';
import { buildMockupPlacements } from '../mockupPlacements';
import { PRINT_DIMENSIONS, PRINTFUL_VARIANT_IDS } from '../printDimensions';
import { printfulOrderFiles } from '../printfulOrder';

function setProject(project: 'roavvy-dev' | 'roavvy-prod') {
  process.env['GCLOUD_PROJECT'] = project;
  process.env['ROAVVY_ENV'] = project === 'roavvy-prod' ? 'prod' : 'dev';
}

afterAll(() => {
  delete process.env['GCLOUD_PROJECT'];
  delete process.env['ROAVVY_ENV'];
});

const BLACK_M = tankKey('Black', 'M');

test('every colour and size is a Printful 857 variant with print dimensions', () => {
  expect(TANK_COLOURS.length * TANK_SIZES.length).toBe(42);
  for (const c of TANK_COLOURS) {
    for (const s of TANK_SIZES) {
      const k = tankKey(c, s);
      expect(TANK_PRINTFUL_VARIANT_IDS[k]).toBeGreaterThan(0);
      expect(PRINTFUL_VARIANT_IDS[k]).toBe(TANK_PRINTFUL_VARIANT_IDS[k]);
      expect(PRINT_DIMENSIONS[k]).toEqual(
        expect.objectContaining({ widthPx: 1800, heightPx: 2400, dpi: 150 }),
      );
    }
  }
  expect(TANK_PRINTFUL_VARIANT_IDS[BLACK_M]).toBe(22546);
});

test('both stores have every tank variant, each GID unique', () => {
  for (const store of [TANK_STORE_GIDS.dev, TANK_STORE_GIDS.prod]) {
    expect(Object.keys(store).sort()).toEqual(
      Object.keys(TANK_PRINTFUL_VARIANT_IDS).sort(),
    );
  }
  const all = [...Object.values(TANK_STORE_GIDS.dev), ...Object.values(TANK_STORE_GIDS.prod)];
  expect(new Set(all).size).toBe(84);
});

test('dev: the tank id maps to the dev variant and back', () => {
  setProject('roavvy-dev');
  const gid = storeVariantGid(BLACK_M)!;
  expect(gid).toBe(TANK_STORE_GIDS.dev[BLACK_M]);
  expect(canonicalVariantGid(gid)).toBe(BLACK_M);
  expect(garmentOf(canonicalVariantGid(gid))).toBe('tank');
  expect(priceVariantGids().tank).toBe(gid);
});

test('prod: the tank id maps to the prod variant and back', () => {
  setProject('roavvy-prod');
  const gid = storeVariantGid(BLACK_M)!;
  expect(gid).toBe(TANK_STORE_GIDS.prod[BLACK_M]);
  expect(canonicalVariantGid(gid)).toBe(BLACK_M);
  expect(priceVariantGids().tank).toBe(gid);
});

test('a tee is still a tee', () => {
  expect(garmentOf('gid://shopify/ProductVariant/47577103466683')).toBe('tee');
});

test("the tank's mark label prints inside", () => {
  const p = buildMockupPlacements('f', null, 'front', true, 'l', {
    placement: 'label_inside',
    area: { top: 0, left: 0, width: 2, height: 0.75 },
  });
  expect(p.map((x) => x.placement)).toEqual(['front', 'label_inside']);
  expect(printfulOrderFiles('f', null, 'l', 'label_inside')).toEqual([
    { type: 'front', url: 'f' },
    { type: 'label_inside', url: 'l' },
  ]);
  // Never beside a back print.
  expect(printfulOrderFiles('f', 'b', 'l', 'label_inside')).toEqual([
    { type: 'front', url: 'f' },
    { type: 'back', url: 'b' },
  ]);
});

// M253 — the women's micro-rib tank (Printful 780).
describe('the micro-rib tank', () => {
  const NAVY_S = ribKey('Navy', 'S');

  test('every colour and size: a Printful 780 variant, a 7"x8" file, both stores', () => {
    expect(RIB_COLOURS.length * RIB_SIZES.length).toBe(36);
    for (const c of RIB_COLOURS) {
      for (const s of RIB_SIZES) {
        const k = ribKey(c, s);
        expect(PRINTFUL_VARIANT_IDS[k]).toBe(RIB_PRINTFUL_VARIANT_IDS[k]);
        expect(PRINT_DIMENSIONS[k]).toEqual(
          expect.objectContaining({ widthPx: 1050, heightPx: 1200, dpi: 150 }),
        );
        expect(RIB_STORE_GIDS.dev[k]).toMatch(/^gid:\/\/shopify\/ProductVariant\//);
        expect(RIB_STORE_GIDS.prod[k]).toMatch(/^gid:\/\/shopify\/ProductVariant\//);
      }
    }
    expect(RIB_PRINTFUL_VARIANT_IDS[NAVY_S]).toBe(20139);
    expect(garmentOf(NAVY_S)).toBe('rib');
  });

  test('each store maps its own variant and back', () => {
    for (const project of ['roavvy-dev', 'roavvy-prod'] as const) {
      setProject(project);
      const gid = storeVariantGid(NAVY_S)!;
      expect(gid).toBe(
        project === 'roavvy-prod' ? RIB_STORE_GIDS.prod[NAVY_S] : RIB_STORE_GIDS.dev[NAVY_S],
      );
      expect(canonicalVariantGid(gid)).toBe(NAVY_S);
      expect(priceVariantGids().rib).not.toBeNull();
    }
  });

  test('its full front mockup is the 7"x8" area; its mark is the outside label', () => {
    const area = { top: 0, left: 0, width: 7, height: 8 };
    const p = buildMockupPlacements('f', null, 'front', true, 'l', undefined, area);
    expect(p[0].layers[0].position).toEqual(area);
    expect(p.map((x) => x.placement)).toEqual(['front', 'label_outside']);
  });
});
