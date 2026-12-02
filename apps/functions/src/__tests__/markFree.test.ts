// M234 — the Roavvy mark: mark-free add-on line, its per-environment GID,
// the outside-label placement, and what reaches Printful.

const mockProjectId = jest.fn();
const mockRoavvyEnv = jest.fn();
jest.mock('../env', () => ({
  isProdEnvironment: () => mockProjectId() === 'roavvy-prod' && mockRoavvyEnv() === 'prod',
}));

import { buildCartLines, CartLineError } from '../cartLines';
import {
  DEV_MARK_FREE_VARIANT_GID,
  PROD_MARK_FREE_VARIANT_GID,
  markFreeVariantGid,
} from '../catalogue';
import { buildMockupPlacements, LABEL_OUTSIDE_AREA } from '../mockupPlacements';
import { printfulOrderFiles, printfulOrderItems } from '../printfulOrder';

const TEE = 'gid://shopify/ProductVariant/1';
const ADDON = 'gid://shopify/ProductVariant/2';

describe('buildCartLines', () => {
  it('mark on (absent / false): the tee alone', () => {
    expect(buildCartLines(TEE, 2, undefined, ADDON)).toEqual([{ merchandiseId: TEE, quantity: 2 }]);
    expect(buildCartLines(TEE, 2, false, ADDON)).toEqual([{ merchandiseId: TEE, quantity: 2 }]);
  });

  it('mark removed: adds the add-on line, one per tee', () => {
    expect(buildCartLines(TEE, 3, true, ADDON)).toEqual([
      { merchandiseId: TEE, quantity: 3 },
      { merchandiseId: ADDON, quantity: 3 },
    ]);
  });

  it('refuses markFree where the add-on is not sold (failed-precondition)', () => {
    let err: unknown;
    try {
      buildCartLines(TEE, 1, true, null);
    } catch (e) {
      err = e;
    }
    expect(err).toBeInstanceOf(CartLineError);
    expect((err as CartLineError).code).toBe('failed-precondition');
  });

  it('refuses a non-boolean markFree (invalid-argument)', () => {
    expect(() => buildCartLines(TEE, 1, 'yes', ADDON)).toThrow(CartLineError);
    try {
      buildCartLines(TEE, 1, 1, ADDON);
    } catch (e) {
      expect((e as CartLineError).code).toBe('invalid-argument');
    }
  });
});

describe('markFreeVariantGid per environment', () => {
  it('dev sells the add-on', () => {
    mockProjectId.mockReturnValue('roavvy-dev');
    mockRoavvyEnv.mockReturnValue('dev');
    expect(markFreeVariantGid()).toBe(DEV_MARK_FREE_VARIANT_GID);
  });

  it('prod has no add-on product yet: null, so markFree is refused there', () => {
    mockProjectId.mockReturnValue('roavvy-prod');
    mockRoavvyEnv.mockReturnValue('prod');
    expect(PROD_MARK_FREE_VARIANT_GID).toBeNull();
    expect(markFreeVariantGid()).toBeNull();
    expect(() => buildCartLines(TEE, 1, true, markFreeVariantGid())).toThrow(
      /not available/,
    );
    // ...while an ordinary tee still sells.
    expect(buildCartLines(TEE, 1, undefined, markFreeVariantGid())).toHaveLength(1);
  });
});

describe('label_outside (the mark on a front-only tee)', () => {
  const front = 'https://x/front.png';
  const back = 'https://x/back.png';
  const label = 'https://x/label.png';

  it('mockup: a front-only tee gets the label as label_outside', () => {
    const p = buildMockupPlacements(front, null, 'front', true, label);
    expect(p.map((x) => x.placement)).toEqual(['front', 'label_outside']);
    expect(p[1].layers).toEqual([{ type: 'file', url: label, position: LABEL_OUTSIDE_AREA }]);
    expect(LABEL_OUTSIDE_AREA).toEqual({ top: 0, left: 0, width: 3, height: 3 });
  });

  it('mockup: never beside a back print (Printful refuses label_outside + back)', () => {
    const p = buildMockupPlacements(front, back, 'front', true, label);
    expect(p.map((x) => x.placement)).toEqual(['front', 'back']);
  });

  it('order: label_outside only without a back file', () => {
    expect(printfulOrderFiles(front, null, label)).toEqual([
      { type: 'front', url: front },
      { type: 'label_outside', url: label },
    ]);
    expect(printfulOrderFiles(front, back, label)).toEqual([
      { type: 'front', url: front },
      { type: 'back', url: back },
    ]);
    expect(printfulOrderFiles(null, back, null)).toEqual([{ type: 'back', url: back }]);
  });
});

describe('Printful order items', () => {
  it('exactly one item, the tee — the mark-free add-on is never sent to Printful', () => {
    const files = printfulOrderFiles(null, 'https://x/back.png', null);
    const items = printfulOrderItems(4012, 2, files);
    expect(items).toEqual([{ variant_id: 4012, quantity: 2, files }]);
    // Whatever the Shopify order carried (tee + add-on lines), the items are
    // built from the config's variant alone.
    expect(items).toHaveLength(1);
  });
});
