// M252 — the women's tank: a second garment keyed by a stable id.

import { canonicalVariantGid, priceVariantGids, storeVariantGid } from '../catalogue';
import {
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
