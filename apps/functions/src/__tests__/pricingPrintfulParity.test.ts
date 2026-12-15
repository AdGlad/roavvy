// M297 (ADR-192) safeguard: pricing only chooses the Shopify variant. The
// Printful order a design produces (variant, files, label, quantity) must be
// byte-for-byte the same whichever priced Shopify variant the buyer paid for,
// for one-side and front-and-back designs alike.

import { canonicalVariantGid } from '../catalogue';
import { GARMENT_PLACEMENTS, garmentOf, tankKey } from '../garments';
import {
  FoundConfig,
  OrderConfig,
  OrderPipelineDeps,
  PrintFiles,
  ShopifyOrderPayload,
  handleShopifyOrder,
} from '../orderPipeline';
import { PRINTFUL_VARIANT_IDS } from '../printDimensions';

const TEE_BLACK_S = 'gid://shopify/ProductVariant/47577103466683'; // prod tee, Printful 474
const OLD_SHOPIFY_LINE = 47577103466683; // the variant every design used before M296
const ONE_SIDE_SHOPIFY_LINE = 48337960992857; // a M296 "One side" variant (dev)

function config(configId: string, variantId: string): OrderConfig {
  return {
    configId,
    userId: 'u1',
    variantId,
    quantity: 1,
    printfulOrderId: null,
    shopifyOrderId: null,
    giftSubject: null,
    giftMessage: null,
  };
}

const FILES: Record<string, PrintFiles> = {
  frontOnly: { front: 'https://signed/front/f.png', back: null, label: 'https://signed/label/f.png' },
  frontAndBack: { front: 'https://signed/front/fb.png', back: 'https://signed/back/fb.png', label: null },
  tankFront: { front: 'https://signed/front/t.png', back: null, label: 'https://signed/label/t.png' },
};

async function printfulBody(configs: Record<string, OrderConfig>, lineVariant: number) {
  const bodies: Array<Record<string, unknown>> = [];
  const deps: OrderPipelineDeps = {
    // M219: the v1 payload is the one this parity test pins.
    printfulApi: 'v1',
    markFreeVariantGid: null,
    findConfig: async (id) => (configs[id] ? ({ uid: 'u1', config: configs[id] } as FoundConfig) : null),
    sessionExists: async () => true,
    updateSession: async () => undefined,
    getOrder: async () => null,
    claimOrder: async () => true,
    findPrintfulOrderId: async () => null,
    writeOrder: async () => undefined,
    updateConfig: async () => undefined,
    markCartItemsPurchased: async () => 1,
    linkArtwork: async () => undefined,
    printFiles: async (f) => FILES[f.config.configId],
    // The production lookups (index.ts).
    printfulVariantId: (v) => PRINTFUL_VARIANT_IDS[canonicalVariantGid(v)] ?? null,
    labelType: (v) => GARMENT_PLACEMENTS[garmentOf(canonicalVariantGid(v))].label,
    printfulApiKey: 'key',
    logoUrl: '',
    submitPrintfulOrder: async (_isTest, body) => {
      bodies.push(body);
      return { ok: true, status: 200, data: { code: 200, result: { id: 1, status: 'draft', items: [] } } };
    },
    cancelDuplicate: async () => 'none',
    now: () => 'NOW',
    log: () => undefined,
    alert: () => undefined,
  };
  const payload: ShopifyOrderPayload = {
    id: 9001,
    order_number: 1001,
    note_attributes: [{ name: 'checkoutSessionId', value: 's1' }],
    line_items: Object.keys(configs).map((id) => ({
      variant_id: lineVariant,
      quantity: 1,
      properties: [{ name: '_merchConfigId', value: id }],
    })),
  };
  await handleShopifyOrder(deps, payload);
  return bodies[0] as { items: unknown };
}

describe('Printful items do not depend on the priced Shopify variant (M297)', () => {
  const configs = {
    frontOnly: config('frontOnly', TEE_BLACK_S),
    frontAndBack: config('frontAndBack', TEE_BLACK_S),
    tankFront: config('tankFront', tankKey('Black', 'M')),
  };

  it('one-side and front-and-back items are exactly as before pricing', async () => {
    const body = await printfulBody(configs, OLD_SHOPIFY_LINE);
    expect(body.items).toEqual([
      {
        variant_id: 474,
        quantity: 1,
        files: [
          { type: 'front', url: 'https://signed/front/f.png' },
          { type: 'label_outside', url: 'https://signed/label/f.png' },
        ],
      },
      {
        variant_id: 474,
        quantity: 1,
        files: [
          { type: 'front', url: 'https://signed/front/fb.png' },
          { type: 'back', url: 'https://signed/back/fb.png' },
        ],
      },
      {
        variant_id: 22546,
        quantity: 1,
        files: [
          { type: 'front', url: 'https://signed/front/t.png' },
          { type: 'label_inside', url: 'https://signed/label/t.png' },
        ],
      },
    ]);
  });

  it('paying with a One side variant gives the identical Printful body', async () => {
    const before = await printfulBody(configs, OLD_SHOPIFY_LINE);
    const after = await printfulBody(configs, ONE_SIDE_SHOPIFY_LINE);
    expect(JSON.stringify(after)).toBe(JSON.stringify(before));
  });
});
