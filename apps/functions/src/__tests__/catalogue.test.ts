// M229 — per-environment Shopify catalogue.

import * as fs from 'fs';
import * as path from 'path';
import {
  PROD_POSTER_PRICE_VARIANT_GID,
  PROD_TSHIRT_PRICE_VARIANT_GID,
  canonicalVariantGid,
  priceVariantGids,
  storeVariantGid,
} from '../catalogue';
import { PRINT_DIMENSIONS, PRINTFUL_VARIANT_IDS } from '../printDimensions';

const realFs = jest.requireActual<typeof fs>('fs');
const mirror = JSON.parse(
  realFs.readFileSync(path.join(__dirname, '../assets/shopify/prod_to_dev_gids.json'), 'utf8'),
);
const source = JSON.parse(
  realFs.readFileSync(
    path.join(__dirname, '../../../../infra/shopify/roavvy-dev/prod_to_dev_gids.json'),
    'utf8',
  ),
);

const PROD_BLACK_S = 'gid://shopify/ProductVariant/47577103466683';
const DEV_BLACK_S = mirror.variants[PROD_BLACK_S] as string;

function setProject(project: 'roavvy-dev' | 'roavvy-prod') {
  process.env['GCLOUD_PROJECT'] = project;
  process.env['ROAVVY_ENV'] = project === 'roavvy-prod' ? 'prod' : 'dev';
}

afterAll(() => {
  delete process.env['GCLOUD_PROJECT'];
  delete process.env['ROAVVY_ENV'];
});

test('functions copy of the GID map matches infra/shopify/roavvy-dev', () => {
  expect(mirror).toEqual(source);
});

test('every mapped prod tee variant is known to the print + Printful tables', () => {
  const prodGids = Object.keys(mirror.variants);
  expect(prodGids).toHaveLength(25);
  for (const gid of prodGids) {
    expect(PRINT_DIMENSIONS[gid]).toBeDefined();
    expect(PRINTFUL_VARIANT_IDS[gid]).toBeGreaterThan(0);
  }
});

describe('canonicalVariantGid', () => {
  test('maps a dev GID back to prod', () => {
    expect(canonicalVariantGid(DEV_BLACK_S)).toBe(PROD_BLACK_S);
  });
  test('passes prod and unknown GIDs through', () => {
    expect(canonicalVariantGid(PROD_BLACK_S)).toBe(PROD_BLACK_S);
    expect(canonicalVariantGid('gid://x')).toBe('gid://x');
  });
});

describe('dev', () => {
  beforeEach(() => setProject('roavvy-dev'));

  test('tee: prod or dev GID → dev store GID', () => {
    expect(storeVariantGid(PROD_BLACK_S)).toBe(DEV_BLACK_S);
    expect(storeVariantGid(DEV_BLACK_S)).toBe(DEV_BLACK_S);
  });

  test('poster is not in the dev store', () => {
    expect(storeVariantGid(PROD_POSTER_PRICE_VARIANT_GID)).toBeNull();
    expect(priceVariantGids()).toEqual({
      tshirt: mirror.variants[PROD_TSHIRT_PRICE_VARIANT_GID],
      poster: null,
      tank: expect.stringMatching(/^gid:\/\/shopify\/ProductVariant\//),
      rib: expect.stringMatching(/^gid:\/\/shopify\/ProductVariant\//),
    });
  });
});

describe('prod', () => {
  beforeEach(() => setProject('roavvy-prod'));

  test('prod GIDs unchanged; a stray dev GID maps to prod', () => {
    expect(storeVariantGid(PROD_BLACK_S)).toBe(PROD_BLACK_S);
    expect(storeVariantGid(DEV_BLACK_S)).toBe(PROD_BLACK_S);
  });

  test('price GIDs are the prod tee + poster', () => {
    expect(priceVariantGids()).toEqual({
      tshirt: PROD_TSHIRT_PRICE_VARIANT_GID,
      poster: PROD_POSTER_PRICE_VARIANT_GID,
      tank: expect.stringMatching(/^gid:\/\/shopify\/ProductVariant\//),
      rib: expect.stringMatching(/^gid:\/\/shopify\/ProductVariant\//),
    });
  });
});
